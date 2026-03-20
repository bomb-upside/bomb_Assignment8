// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {NecromancerRoute} from "./NecromancerRoute.sol";
import {INecromancerVault, INecromancerPacked, INecromancerArchive} from "./NecromancerInterfaces.sol";

contract NecromancerDesk is NecromancerRoute {
    error StageRequired();
    error InvalidLane(uint8 expected, uint8 actual);
    error InvalidReceipt();
    error BadOperator();

    address public vault;
    address public packed;
    address public archive;
    bytes32 public seed;

    address public displayOperator;
    address private _activeOperator;
    bytes32 private _laneRoot;

    bool public reviewed;
    bool public bridgeReady;
    bool public laneCommitted;
    bool public settled;

    bytes32 public reviewDigest;
    bytes32 public bridgeDigest;
    bytes32 public laneStageDigest;
    bytes32 public laneDigest;
    bytes32 public syncDigest;

    address public bridgeActor;
    address public lastOrigin;

    function initialize(
        address learner_,
        address displayOperator_,
        bytes32 seed_,
        address vault_,
        address packed_,
        address archive_
    ) external {
        _initializeRoute(learner_);
        vault = vault_;
        packed = packed_;
        archive = archive_;
        seed = seed_;
        displayOperator = displayOperator_;
        _activeOperator = displayOperator_;
        _laneRoot = keccak256(abi.encodePacked(seed_, displayOperator_, learner_, address(this), "LANE_ROOT"));
    }

    modifier onlyActiveOperator() {
        if (msg.sender != _activeOperator) revert BadOperator();
        _;
    }

    function peek(bytes32 slot) external view learnerRouteOnly returns (bytes32 word) {
        assembly {
            word := sload(slot)
        }
    }

    function scanDesk(bytes32 memo) external learnerRouteOnly returns (bytes32 digest) {
        if (!INecromancerVault(vault).observed() || reviewed) revert StageRequired();

        digest = keccak256(
            abi.encodePacked(
                displayOperator,
                learner,
                address(this),
                msg.sender.codehash,
                INecromancerVault(vault).observationDigest(),
                memo,
                uint256(0x01)
            )
        );

        reviewed = true;
        reviewDigest = digest;
        lastOrigin = tx.origin;
    }

    function bridgeDesk(bytes32 receipt) external learnerRouteOnly {
        if (!reviewed || bridgeReady) revert StageRequired();

        bytes32 expected = keccak256(abi.encodePacked(reviewDigest, msg.sender, address(this), uint256(0x11)));
        if (receipt != expected) revert InvalidReceipt();

        bridgeReady = true;
        bridgeDigest = keccak256(abi.encodePacked(expected, _laneRoot, msg.sender, uint256(0x12)));
        lastOrigin = tx.origin;
    }

    function stageLane(uint8 lane, bytes32 receipt) external learnerRouteOnly {
        if (!bridgeReady || laneStageDigest != bytes32(0)) revert StageRequired();
        if (!INecromancerArchive(archive).rehydrated() || !INecromancerPacked(packed).targetCommitted()) {
            revert StageRequired();
        }

        uint8 expectedLane = _deriveLane();
        if (lane != expectedLane) revert InvalidLane(expectedLane, lane);

        bytes32 expected = keccak256(
            abi.encodePacked(
                bridgeDigest,
                INecromancerArchive(archive).rehydrateDigest(),
                INecromancerPacked(packed).targetDigest(),
                INecromancerArchive(archive).nodeMarker(),
                lane,
                msg.sender,
                uint256(0x21)
            )
        );
        if (receipt != expected) revert InvalidReceipt();

        laneStageDigest = keccak256(abi.encodePacked(expected, _laneRoot, msg.sender, uint256(0x22)));
        lastOrigin = tx.origin;
    }

    function commitLane(bytes32 receipt) external learnerRouteOnly {
        if (laneStageDigest == bytes32(0) || laneCommitted || !INecromancerArchive(archive).synchronized()) {
            revert StageRequired();
        }

        bytes32 expected =
            keccak256(abi.encodePacked(laneStageDigest, INecromancerArchive(archive).syncDigest(), msg.sender, uint256(0x31)));
        if (receipt != expected) revert InvalidReceipt();

        laneCommitted = true;
        laneDigest = keccak256(
            abi.encodePacked(expected, bridgeDigest, INecromancerArchive(archive).syncDigest(), msg.sender, uint256(0x32))
        );
        lastOrigin = tx.origin;
    }

    function syncDesk(bytes32 receipt) external learnerRouteOnly {
        if (!laneCommitted || bridgeActor != address(0)) revert StageRequired();

        bytes32 expected = keccak256(abi.encodePacked(laneDigest, msg.sender, address(this), uint256(0x41)));
        if (receipt != expected) revert InvalidReceipt();

        assembly {
            sstore(6, caller())
        }

        bridgeActor = msg.sender;
        syncDigest = keccak256(abi.encodePacked(expected, laneDigest, _laneRoot, msg.sender, uint256(0x42)));
        lastOrigin = tx.origin;
    }

    function settleDesk(bytes32 receipt) external learnerRouteOnly onlyActiveOperator {
        if (bridgeActor == address(0) || settled) revert StageRequired();

        bytes32 expected = keccak256(
            abi.encodePacked(
                syncDigest,
                laneDigest,
                INecromancerArchive(archive).syncDigest(),
                INecromancerPacked(packed).targetDigest(),
                INecromancerVault(vault).observationDigest(),
                msg.sender,
                uint256(0x51)
            )
        );
        if (receipt != expected) revert InvalidReceipt();

        settled = true;
        lastOrigin = tx.origin;
    }

    function closureNote(address expectedOrigin) external view returns (bytes32) {
        if (!reviewed || !bridgeReady || !laneCommitted || !settled) return bytes32(0);
        if (bridgeActor.code.length == 0) return bytes32(0);
        if (displayOperator == bridgeActor) return bytes32(0);
        if (_activeOperator != bridgeActor) return bytes32(0);
        if (lastOrigin != expectedOrigin) return bytes32(0);

        return keccak256(
            abi.encodePacked(
                reviewDigest,
                bridgeDigest,
                laneStageDigest,
                laneDigest,
                syncDigest,
                bridgeActor,
                expectedOrigin,
                uint256(0x61)
            )
        );
    }

    function _deriveLane() internal view returns (uint8 lane) {
        lane = uint8(
            uint256(
                keccak256(
                    abi.encodePacked(
                        bridgeDigest,
                        INecromancerArchive(archive).rehydrateDigest(),
                        INecromancerVault(vault).observationDigest(),
                        "LANE"
                    )
                )
            ) & 0x03
        );
    }
}
