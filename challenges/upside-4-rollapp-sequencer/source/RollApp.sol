// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.24;

import "./Interface/IStateStorage.sol";
import "./Interface/ISequencer.sol";

contract RollApp {
    IStateStorage public stateStorage;
    ISequencer public sequencer;
    uint256 public maxData;

    mapping(address => mapping(bytes32 => bool)) public commitments;
    mapping(address => mapping(bytes32 => IStateStorage.State)) internal stateFinalized;

    error InvalidCaller();
    error TransferFailed();
    error InvalidProof();
    error InvalidDataLength(uint256 dataLength, uint256 maxLength);
    error Sequenced();
    error FailedStateUpdate();

    event StateCommitmentsUpdated(address indexed, bytes32 indexed, bytes32, bytes32[]);
    event HandleState(address indexed, bool);
    event ExecState(address indexed, bytes32 indexed);

    constructor(uint256 _maxData, address _stateStorage, address _sequencer) {
        maxData = _maxData;
        stateStorage = IStateStorage(_stateStorage);
        sequencer = ISequencer(_sequencer);
    }

    function handleState(IStateStorage.State calldata _state) external {
        if (_state._data.length > maxData) {
            revert InvalidDataLength({ dataLength: _state._data.length, maxLength: maxData });
        }

        bytes memory formattedData = sequencer.compressStateCommitments(_state);
        bytes32 _leaf = keccak256(abi.encodePacked(formattedData));
        address learner = tx.origin;
        if (commitments[learner][_leaf]) {
            revert Sequenced();
        }
        commitments[learner][_leaf] = true;
        emit HandleState(msg.sender, true);
    }

    function execState(bytes32 _stateHash) external {
        address learner = tx.origin;
        IStateStorage.State memory _execStateData = stateFinalized[learner][_stateHash];
        if (_execStateData._data.length == 0) {
            revert FailedStateUpdate();
        }

        bytes memory _seq_data = sequencer.formatData(_execStateData._data);
        delete stateFinalized[learner][_stateHash];

        (bool success,) = address(_execStateData._dst).call(_seq_data);
        if (!success) {
            revert TransferFailed();
        }

        emit ExecState(msg.sender, _stateHash);
    }

    function updateState(IStateStorage.State calldata _state, bytes32[] calldata proof)
        external
        returns (bytes32)
    {
        return _verifyProof(_state, proof);
    }

    function _verifyProof(IStateStorage.State memory _state, bytes32[] calldata proof)
        internal
        returns (bytes32)
    {
        if (proof.length == 0) {
            revert InvalidProof();
        }

        address learner = tx.origin;
        bytes32 _leaf = keccak256(abi.encodePacked(sequencer.compressStateCommitments(_state)));
        if (commitments[learner][_leaf]) {
            revert Sequenced();
        }

        if (!verify(proof, stateStorage.getMerkleProofRoot(), _leaf)) {
            revert InvalidProof();
        }

        commitments[learner][_leaf] = true;
        bytes32 _stateHash = keccak256(abi.encode(_state));
        stateFinalized[learner][_stateHash] = _state;
        emit StateCommitmentsUpdated(msg.sender, _stateHash, _leaf, proof);
        return _stateHash;
    }

    function getCommitments(bytes32 _leaf) external view returns (bool) {
        return commitments[tx.origin][_leaf];
    }

    receive() external payable {
        revert InvalidCaller();
    }

    function verify(bytes32[] calldata proof, bytes32 root, bytes32 leaf)
        internal
        pure
        returns (bool isValid)
    {
        /// @solidity memory-safe-assembly
        assembly {
            if proof.length {
                let end := add(proof.offset, shl(5, proof.length))

                let offset := proof.offset

                for { } 1 { } {
                    let leafSlot := shl(5, gt(leaf, calldataload(offset)))

                    mstore(leafSlot, leaf)
                    mstore(xor(leafSlot, 32), calldataload(offset))

                    leaf := keccak256(0, 64)

                    offset := add(offset, 32)

                    if iszero(lt(offset, end)) { break }
                }
            }
            isValid := eq(leaf, root)
        }
    }
}
