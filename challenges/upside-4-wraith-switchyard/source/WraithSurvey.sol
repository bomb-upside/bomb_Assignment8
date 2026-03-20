// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {WraithRoute} from "./WraithRoute.sol";
import {IWraithKernel} from "./WraithInterfaces.sol";

contract WraithSurvey is WraithRoute {
    error StageRequired();
    error InvalidSlot(uint8 slot);
    error InvalidMemo();
    error InvalidTicket();
    error InvalidProfile();
    error InvalidPayload();
    error ParticipantMismatch(address expected, address actual);

    uint256 private constant _MAGIC = 0xA11CE;

    address public kernel;
    bytes32 public seed;
    address public liveTarget;
    address public operator;
    address public lastOrigin;

    bool public surveyCommitted;
    bool public usedSilent;
    bool public usedPrecompile;
    bool public usedLive;

    uint8 public dispatchMask;
    uint8 public stagedOperation;

    bytes32 public surveyTrace;
    bytes32 public surveyDigest;
    bytes32 public dispatchDigest;
    bytes32 public stagedTicket;

    address[3] private _candidates;
    mapping(uint8 => bytes32) public rawDigestBySlot;
    mapping(uint8 => uint8) public profileBySlot;

    function initialize(address learner_, bytes32 seed_, address kernel_) external {
        _initializeRoute(learner_);
        seed = seed_;
        kernel = kernel_;
        liveTarget = address(new WraithLiveTarget());

        address phantom = address(uint160(uint256(seed_)));
        for (uint256 i = 0; i < 6; ++i) {
            if (phantom != address(0) && phantom != address(this) && phantom != liveTarget && phantom.code.length == 0 && !_isPrecompile(phantom)) {
                break;
            }
            phantom = address(uint160(uint256(keccak256(abi.encodePacked(seed_, i, "PHANTOM")))));
        }

        address precompile = address(uint160(0x04));
        uint8 phantomSlot = uint8(uint256(seed_) % 3);
        uint8 precompileSlot = uint8((uint256(seed_) >> 8) % 3);
        if (precompileSlot == phantomSlot) {
            precompileSlot = uint8((precompileSlot + 1) % 3);
        }
        uint8 liveSlot;
        for (uint8 i = 0; i < 3; ++i) {
            if (i != phantomSlot && i != precompileSlot) {
                liveSlot = i;
                break;
            }
        }

        _candidates[phantomSlot] = phantom;
        _candidates[precompileSlot] = precompile;
        _candidates[liveSlot] = liveTarget;
    }

    function candidateAt(uint8 slot) external view returns (address) {
        return _candidate(slot);
    }

    function dispatchComplete() public view returns (bool) {
        return dispatchMask == 0x07;
    }

    function survey(uint8 slot) external learnerRouteOnly returns (bytes32 digest, bytes memory ret) {
        _bindOperator();
        address target = _candidate(slot);
        uint8 profile;
        bytes memory payload;
        bool mustReturnWord;

        if (_isPrecompile(target)) {
            payload = _precompilePayload();
            (bool ok, bytes memory response) = target.call(payload);
            if (!ok || keccak256(response) != keccak256(payload)) revert InvalidProfile();
            profile = 2;
            ret = response;
        } else if (target == liveTarget) {
            payload = _livePayload();
            mustReturnWord = true;
            (bool ok, bytes memory response) = target.call(payload);
            if (!ok || response.length < 32 || abi.decode(response, (uint256)) != _liveWord()) revert InvalidProfile();
            profile = 3;
            ret = response;
        } else {
            payload = bytes("");
            (bool ok, bytes memory response) = target.call(payload);
            if (!ok || response.length != 0 || target.code.length != 0) revert InvalidProfile();
            profile = 1;
            ret = response;
        }

        digest = keccak256(
            abi.encodePacked(target, keccak256(payload), mustReturnWord, keccak256(ret), ret.length, profile)
        );

        rawDigestBySlot[slot] = digest;
        profileBySlot[slot] = profile;
        surveyTrace = keccak256(abi.encodePacked(surveyTrace, slot, digest, profile, keccak256(ret)));
        lastOrigin = tx.origin;
    }

    function sealSurvey(bytes32 memo) external learnerRouteOnly returns (bytes32 digest) {
        _assertOperator();
        if (surveyCommitted) revert StageRequired();
        if (rawDigestBySlot[0] == bytes32(0) || rawDigestBySlot[1] == bytes32(0) || rawDigestBySlot[2] == bytes32(0)) {
            revert StageRequired();
        }

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                IWraithKernel(kernel).pulseDigest(),
                rawDigestBySlot[0],
                rawDigestBySlot[1],
                rawDigestBySlot[2],
                surveyTrace,
                msg.sender,
                uint256(0x11)
            )
        );
        if (memo != expectedMemo) revert InvalidMemo();

        surveyCommitted = true;
        surveyDigest = keccak256(
            abi.encodePacked(expectedMemo, surveyTrace, rawDigestBySlot[0], rawDigestBySlot[1], rawDigestBySlot[2], msg.sender)
        );
        dispatchDigest = surveyDigest;
        lastOrigin = tx.origin;
        return surveyDigest;
    }

    function stageSilent(bytes32 memo) external learnerRouteOnly {
        _stageOperation(0, memo);
    }

    function commitSilent(bytes32 ticket) external learnerRouteOnly returns (bytes memory out) {
        return _commitOperation(0, ticket);
    }

    function stagePrecompile(bytes32 memo) external learnerRouteOnly {
        _stageOperation(1, memo);
    }

    function commitPrecompile(bytes32 ticket) external learnerRouteOnly returns (bytes memory out) {
        return _commitOperation(1, ticket);
    }

    function stageLive(bytes32 memo) external learnerRouteOnly {
        _stageOperation(2, memo);
    }

    function commitLive(bytes32 ticket) external learnerRouteOnly returns (bytes memory out) {
        return _commitOperation(2, ticket);
    }

    function _stageOperation(uint8 op, bytes32 memo) internal {
        _assertOperator();
        if (!surveyCommitted || stagedTicket != bytes32(0)) revert StageRequired();
        if ((dispatchMask & (1 << op)) != 0) revert StageRequired();

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                surveyDigest,
                IWraithKernel(kernel).pulseDigest(),
                dispatchDigest,
                dispatchMask,
                op,
                msg.sender,
                uint256(0x31)
            )
        );
        if (memo != expectedMemo) revert InvalidMemo();

        stagedOperation = op;
        stagedTicket = keccak256(
            abi.encodePacked(expectedMemo, dispatchDigest, dispatchMask, op, msg.sender, uint256(0x32))
        );
        lastOrigin = tx.origin;
    }

    function _commitOperation(uint8 op, bytes32 ticket) internal returns (bytes memory out) {
        _assertOperator();
        if (!surveyCommitted || stagedTicket == bytes32(0) || stagedOperation != op) revert StageRequired();

        bytes memory payload;
        address target;
        bool mustReturnWord;

        if (op == 0) {
            target = _candidate(_slotForProfile(1));
            payload = bytes("");
            mustReturnWord = false;
        } else if (op == 1) {
            target = _candidate(_slotForProfile(2));
            payload = _precompilePayload();
            mustReturnWord = false;
        } else if (op == 2) {
            target = _candidate(_slotForProfile(3));
            payload = _livePayload();
            mustReturnWord = true;
        } else {
            revert InvalidPayload();
        }

        bytes32 expectedTicket = keccak256(
            abi.encodePacked(stagedTicket, keccak256(payload), mustReturnWord, dispatchDigest, surveyDigest, uint256(0x33))
        );
        if (ticket != expectedTicket) revert InvalidTicket();

        (bool ok, bytes memory ret) = target.call(payload);
        if (!ok) revert InvalidPayload();
        if (op == 0) {
            if (ret.length != 0 || target.code.length != 0) revert InvalidPayload();
            usedSilent = true;
        } else if (op == 1) {
            if (keccak256(ret) != keccak256(payload)) revert InvalidPayload();
            usedPrecompile = true;
        } else {
            if (ret.length < 32 || abi.decode(ret, (uint256)) != _liveWord()) revert InvalidPayload();
            usedLive = true;
        }

        dispatchMask |= uint8(1 << op);
        dispatchDigest = keccak256(
            abi.encodePacked(dispatchDigest, op, target, keccak256(ret), dispatchMask, msg.sender, uint256(0x34))
        );
        stagedTicket = bytes32(0);
        stagedOperation = 0;
        lastOrigin = tx.origin;
        out = ret;
    }

    function _slotForProfile(uint8 profile) internal view returns (uint8 slot) {
        for (uint8 i = 0; i < 3; ++i) {
            if (profileBySlot[i] == profile) {
                return i;
            }
        }
        revert InvalidProfile();
    }

    function _candidate(uint8 slot) internal view returns (address) {
        if (slot >= 3) revert InvalidSlot(slot);
        return _candidates[slot];
    }

    function _precompilePayload() internal view returns (bytes memory payload) {
        payload = abi.encodePacked(bytes8(seed), bytes16(surveyTrace), bytes8(IWraithKernel(kernel).auditDigest()));
    }

    function _livePayload() internal view returns (bytes memory payload) {
        payload = abi.encodeCall(WraithLiveTarget.settle, (_liveTicket()));
    }

    function _liveTicket() internal view returns (bytes32) {
        return keccak256(abi.encodePacked(surveyDigest, IWraithKernel(kernel).pulseDigest(), learner, uint256(_MAGIC)));
    }

    function _liveWord() internal view returns (uint256) {
        return uint256(keccak256(abi.encodePacked(_liveTicket(), uint256(_MAGIC))));
    }

    function _isPrecompile(address target) internal pure returns (bool) {
        uint160 x = uint160(target);
        return x > 0 && x <= 0x0A;
    }

    function _bindOperator() internal {
        if (operator == address(0)) {
            operator = msg.sender;
        } else if (operator != msg.sender) {
            revert ParticipantMismatch(operator, msg.sender);
        }
    }

    function _assertOperator() internal view {
        if (operator == address(0)) revert StageRequired();
        if (operator != msg.sender) revert ParticipantMismatch(operator, msg.sender);
    }
}

contract WraithLiveTarget {
    uint256 private constant _MAGIC = 0xA11CE;

    function settle(bytes32 ticket) external pure returns (uint256 word) {
        word = uint256(keccak256(abi.encodePacked(ticket, uint256(_MAGIC))));
    }
}
