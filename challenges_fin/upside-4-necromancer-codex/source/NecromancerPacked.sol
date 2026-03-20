// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {NecromancerRoute} from "./NecromancerRoute.sol";
import {INecromancerVault} from "./NecromancerInterfaces.sol";

contract NecromancerPacked is NecromancerRoute {
    error StageRequired();
    error InvalidWitness();
    error InvalidMid(uint64 expected, uint64 actual);

    address public vault;
    bytes32 public seed;

    uint256 private packedWord;

    bool public pivotCommitted;
    bool public targetCommitted;
    bool public targetStaged;

    bytes32 public pivotTicket;
    bytes32 public targetTicket;
    bytes32 public pivotDigest;
    bytes32 public targetDigest;

    uint64 public stagedPivotMid;
    uint64 public stagedTargetMid;
    uint64 public expectedTargetMid;
    address public lastOrigin;

    function initialize(address learner_, bytes32 seed_, address vault_) external {
        _initializeRoute(learner_);
        vault = vault_;
        seed = seed_;
        packedWord = _pack(
            uint128(uint256(keccak256(abi.encodePacked(seed_, "LOW")))),
            uint64(uint256(keccak256(abi.encodePacked(seed_, "MID")))),
            uint64(uint256(keccak256(abi.encodePacked(seed_, "HIGH"))))
        );
    }

    function peek(bytes32 slot) external view learnerRouteOnly returns (bytes32 word) {
        assembly {
            word := sload(slot)
        }
    }

    function packedBoundaryDigest() public view returns (bytes32) {
        (uint128 low,, uint64 high) = _unpack();
        return keccak256(abi.encodePacked(low, high));
    }

    function targetReached() public view returns (bool) {
        (, uint64 mid,) = _unpack();
        return targetCommitted && mid == expectedTargetMid;
    }

    function stagePivot(bytes32 witness) external learnerRouteOnly returns (bytes32 nextTicket) {
        if (!INecromancerVault(vault).observed() || pivotTicket != bytes32(0) || pivotCommitted) {
            revert StageRequired();
        }

        (, uint64 current,) = _unpack();
        bytes32 observationDigest = INecromancerVault(vault).observationDigest();
        uint64 nextMid = _derivePivotMid(observationDigest, current);
        bytes32 boundary = packedBoundaryDigest();
        bytes32 expected =
            keccak256(abi.encodePacked(observationDigest, current, nextMid, boundary, msg.sender, uint256(0x31)));
        if (witness != expected) revert InvalidWitness();

        stagedPivotMid = nextMid;
        pivotTicket =
            keccak256(abi.encodePacked(observationDigest, current, nextMid, boundary, msg.sender, uint256(0x32)));
        nextTicket = pivotTicket;
        lastOrigin = tx.origin;
    }

    function stageTarget(bytes32 witness) external learnerRouteOnly returns (bytes32 nextTicket) {
        if (!INecromancerVault(vault).observed() || targetStaged || targetCommitted) revert StageRequired();
        if (pivotTicket == bytes32(0) && !pivotCommitted) revert StageRequired();

        bytes32 observationDigest = INecromancerVault(vault).observationDigest();
        uint64 baseMid = pivotCommitted ? _currentMid() : stagedPivotMid;
        bytes32 gate = pivotCommitted ? pivotDigest : pivotTicket;
        uint64 nextMid = _deriveTargetMid(observationDigest, gate, baseMid);
        bytes32 boundary = packedBoundaryDigest();
        bytes32 expected =
            keccak256(abi.encodePacked(gate, observationDigest, baseMid, nextMid, boundary, msg.sender, uint256(0x41)));
        if (witness != expected) revert InvalidWitness();

        stagedTargetMid = nextMid;
        targetTicket =
            keccak256(abi.encodePacked(gate, observationDigest, baseMid, nextMid, boundary, msg.sender, uint256(0x42)));
        targetStaged = true;
        nextTicket = targetTicket;
        lastOrigin = tx.origin;
    }

    function commitPivot(uint64 expectedMid, uint64 newMid, bytes32 witness) external learnerRouteOnly {
        if (!INecromancerVault(vault).observed() || pivotTicket == bytes32(0) || pivotCommitted) {
            revert StageRequired();
        }

        (, uint64 current,) = _unpack();
        if (current != expectedMid) revert InvalidMid(expectedMid, current);
        if (newMid != stagedPivotMid) revert InvalidMid(stagedPivotMid, newMid);

        bytes32 boundary = packedBoundaryDigest();
        bytes32 expected =
            keccak256(abi.encodePacked(pivotTicket, expectedMid, newMid, boundary, msg.sender, uint256(0x33)));
        if (witness != expected) revert InvalidWitness();

        _writeMid(newMid);
        pivotCommitted = true;
        pivotDigest = keccak256(abi.encodePacked(pivotTicket, boundary, newMid, msg.sender, uint256(0x34)));
        pivotTicket = bytes32(0);
        stagedPivotMid = 0;
        lastOrigin = tx.origin;
    }

    function commitTarget(uint64 expectedMid, uint64 newMid, bytes32 witness) external learnerRouteOnly {
        if (!pivotCommitted || !targetStaged || targetTicket == bytes32(0) || targetCommitted) revert StageRequired();

        (, uint64 current,) = _unpack();
        if (current != expectedMid) revert InvalidMid(expectedMid, current);
        if (newMid != stagedTargetMid) revert InvalidMid(stagedTargetMid, newMid);

        bytes32 boundary = packedBoundaryDigest();
        bytes32 expected =
            keccak256(abi.encodePacked(targetTicket, expectedMid, newMid, boundary, msg.sender, uint256(0x43)));
        if (witness != expected) revert InvalidWitness();

        _writeMid(newMid);
        targetCommitted = true;
        expectedTargetMid = newMid;
        targetDigest = keccak256(
            abi.encodePacked(
                targetTicket,
                pivotDigest,
                INecromancerVault(vault).observationDigest(),
                boundary,
                newMid,
                msg.sender,
                uint256(0x44)
            )
        );
        targetTicket = bytes32(0);
        stagedTargetMid = 0;
        lastOrigin = tx.origin;
    }

    function _currentMid() internal view returns (uint64 mid) {
        (, mid,) = _unpack();
    }

    function _derivePivotMid(bytes32 digest, uint64 currentMid) internal pure returns (uint64 nextMid) {
        nextMid = uint64(uint256(keccak256(abi.encodePacked(digest, "PIVOT"))));
        if (nextMid == currentMid) {
            nextMid ^= 0x0101010101010101;
        }
    }

    function _deriveTargetMid(bytes32 observeDigest, bytes32 gateDigest, uint64 currentMid)
        internal
        pure
        returns (uint64 nextMid)
    {
        nextMid = uint64(uint256(keccak256(abi.encodePacked(observeDigest, gateDigest, "TARGET"))));
        if (nextMid == currentMid) {
            nextMid ^= 0x0202020202020202;
        }
    }

    function _pack(uint128 low, uint64 mid, uint64 high) internal pure returns (uint256 word) {
        word = uint256(low);
        word |= uint256(mid) << 128;
        word |= uint256(high) << 192;
    }

    function _unpack() internal view returns (uint128 low, uint64 mid, uint64 high) {
        uint256 word = packedWord;
        low = uint128(word);
        mid = uint64(word >> 128);
        high = uint64(word >> 192);
    }

    function _writeMid(uint64 newMid) internal {
        (uint128 low,, uint64 high) = _unpack();
        packedWord = _pack(low, newMid, high);
    }
}
