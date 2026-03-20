// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseChallenge} from "./BaseChallenge.sol";
import {NecromancerVault} from "./NecromancerVault.sol";
import {NecromancerPacked} from "./NecromancerPacked.sol";
import {NecromancerArchive} from "./NecromancerArchive.sol";
import {NecromancerDesk} from "./NecromancerDesk.sol";
import {INecromancerDesk} from "./NecromancerInterfaces.sol";

contract Necromancer is BaseChallenge {
    string private constant _PROBLEM_NAME = "Necromancer";
    bytes32 private constant _PROBLEM_HASH = keccak256(abi.encodePacked(_PROBLEM_NAME));

    mapping(address => address) public vaultByLearner;
    mapping(address => address) public packedByLearner;
    mapping(address => address) public archiveByLearner;
    mapping(address => address) public deskByLearner;

    function problemName() public pure override returns (string memory) {
        return _PROBLEM_NAME;
    }

    function problemHash() public pure override returns (bytes32) {
        return _PROBLEM_HASH;
    }

    function targetAddress() external view returns (address) {
        return address(this);
    }

    function components() external view returns (address vault, address packed, address archive, address desk) {
        return _components(tx.origin);
    }

    function _init(address learner, bytes32 seed) internal override {
        address displayOperator = _deriveDisplayOperator(seed, learner);

        address vault = address(new NecromancerVault());
        NecromancerVault(vault).initialize(learner, seed);

        address packed = address(new NecromancerPacked());
        NecromancerPacked(packed).initialize(learner, seed, vault);

        address archive = address(new NecromancerArchive());
        NecromancerArchive(archive).initialize(learner, seed, vault, packed);

        address desk = address(new NecromancerDesk());
        NecromancerDesk(desk).initialize(learner, displayOperator, seed, vault, packed, archive);

        vaultByLearner[learner] = vault;
        packedByLearner[learner] = packed;
        archiveByLearner[learner] = archive;
        deskByLearner[learner] = desk;
        seedByLearner[learner] = seed;
    }

    function _verify(address learner, bytes32) internal view override returns (bool) {
        (address vault, address packed, address archive, address desk) = _components(learner);
        if (vault == address(0) || packed == address(0) || archive == address(0) || desk == address(0)) return false;
        return INecromancerDesk(desk).closureNote(learner) != bytes32(0);
    }

    function _components(address learner)
        internal
        view
        returns (address vault, address packed, address archive, address desk)
    {
        vault = vaultByLearner[learner];
        packed = packedByLearner[learner];
        archive = archiveByLearner[learner];
        desk = deskByLearner[learner];
    }

    function _deriveDisplayOperator(bytes32 seed, address learner) internal pure returns (address derived) {
        for (uint256 i = 0; i < 8; ++i) {
            derived = address(uint160(uint256(keccak256(abi.encodePacked(seed, "NECROMANCER_DISPLAY", i)))));
            if (derived != address(0) && derived != learner) {
                return derived;
            }
        }
        revert("DISPLAY_DERIVE_FAIL");
    }
}
