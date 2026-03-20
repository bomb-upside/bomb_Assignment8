// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {NecromancerRoute} from "./NecromancerRoute.sol";
import {INecromancerVault, INecromancerPacked} from "./NecromancerInterfaces.sol";

contract NecromancerArchive is NecromancerRoute {
    error StageRequired();
    error InvalidObservation();
    error InvalidMarker(uint256 expected, uint256 actual);

    struct Node {
        uint256 marker;
        mapping(uint256 => uint256) payload;
    }

    address public vault;
    address public packed;
    bytes32 public seed;
    uint256 public orphanKey;
    uint256 public orphanValue;

    Node private node;

    bool public markerObserved;
    bool public payloadObserved;
    bool public surveySealed;
    bool public archived;
    bool public rehydrated;
    bool public synchronized;

    bytes32 public markerTicket;
    bytes32 public payloadTicket;
    bytes32 public surveyDigest;
    bytes32 public archiveDigest;
    bytes32 public restoreTicket;
    bytes32 public rehydrateDigest;
    bytes32 public syncDigest;

    bytes32 public observedMarkerWord;
    bytes32 public observedPayloadWord;
    uint256 public stagedMarker;
    address public lastOrigin;

    function initialize(address learner_, bytes32 seed_, address vault_, address packed_) external {
        _initializeRoute(learner_);
        vault = vault_;
        packed = packed_;
        seed = seed_;

        orphanKey = uint256(keccak256(abi.encodePacked(seed_, "ORPHAN_KEY")));
        orphanValue = uint256(keccak256(abi.encodePacked(seed_, "ORPHAN_VALUE")));
        node.marker = 1;
        node.payload[orphanKey] = orphanValue;
    }

    function observeMarker(bytes32 markerWord) external learnerRouteOnly {
        if (markerObserved || surveySealed) revert StageRequired();
        bytes32 expectedMarker = bytes32(uint256(1));
        if (markerWord != expectedMarker) revert InvalidObservation();

        observedMarkerWord = expectedMarker;
        markerObserved = true;
        markerTicket = keccak256(abi.encodePacked(seed, expectedMarker, orphanKey, msg.sender, uint256(0x01)));
        lastOrigin = tx.origin;
    }

    function observePayload(bytes32 payloadWord, bytes32 memo) external learnerRouteOnly {
        if (payloadObserved || surveySealed) revert StageRequired();

        bytes32 expectedPayload = bytes32(orphanValue);
        bytes32 expectedMemo =
            keccak256(abi.encodePacked(seed, expectedPayload, orphanKey, msg.sender, uint256(0x11)));
        if (payloadWord != expectedPayload || memo != expectedMemo) revert InvalidObservation();

        observedPayloadWord = payloadWord;
        payloadObserved = true;
        payloadTicket = keccak256(abi.encodePacked(seed, expectedPayload, orphanKey, msg.sender, uint256(0x12)));
        lastOrigin = tx.origin;
    }

    function sealSurvey(bytes32 memo) external learnerRouteOnly {
        if (!markerObserved || !payloadObserved || surveySealed) revert StageRequired();

        bytes32 expectedMemo =
            keccak256(abi.encodePacked(markerTicket, payloadTicket, observedMarkerWord, observedPayloadWord, uint256(0x19)));
        if (memo != expectedMemo) revert InvalidObservation();

        surveySealed = true;
        surveyDigest = keccak256(
            abi.encodePacked(seed, markerTicket, payloadTicket, observedMarkerWord, observedPayloadWord, msg.sender)
        );
        lastOrigin = tx.origin;
    }

    function archiveNode(bytes32 memo) external learnerRouteOnly {
        if (!surveySealed || archived) revert StageRequired();

        bytes32 expectedMemo =
            keccak256(abi.encodePacked(surveyDigest, orphanKey, markerTicket, payloadTicket, msg.sender, uint256(0x21)));
        if (memo != expectedMemo) revert InvalidObservation();

        delete node;
        archived = true;
        archiveDigest = keccak256(abi.encodePacked(expectedMemo, surveyDigest, orphanValue, msg.sender, uint256(0x22)));
        lastOrigin = tx.origin;
    }

    function stageRehydrate(uint256 markerValue, bytes32 memo) external learnerRouteOnly {
        if (!archived || rehydrated || restoreTicket != bytes32(0) || !INecromancerPacked(packed).targetCommitted()) {
            revert StageRequired();
        }
        if (!INecromancerVault(vault).observed()) revert StageRequired();

        uint256 expectedMarker = _deriveExpectedMarker();
        if (markerValue != expectedMarker) revert InvalidMarker(expectedMarker, markerValue);

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                archiveDigest,
                INecromancerVault(vault).observationDigest(),
                INecromancerPacked(packed).targetDigest(),
                surveyDigest,
                expectedMarker,
                orphanKey,
                msg.sender,
                uint256(0x31)
            )
        );
        if (memo != expectedMemo) revert InvalidObservation();

        stagedMarker = expectedMarker;
        restoreTicket =
            keccak256(abi.encodePacked(expectedMemo, expectedMarker, orphanKey, msg.sender, uint256(0x32)));
        lastOrigin = tx.origin;
    }

    function rehydrateNode(bytes32 memo) external learnerRouteOnly {
        if (!archived || rehydrated || restoreTicket == bytes32(0) || stagedMarker == 0) revert StageRequired();

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                restoreTicket,
                stagedMarker,
                INecromancerPacked(packed).packedBoundaryDigest(),
                msg.sender,
                uint256(0x33)
            )
        );
        if (memo != expectedMemo) revert InvalidObservation();

        node.marker = stagedMarker;
        rehydrated = true;
        rehydrateDigest = keccak256(abi.encodePacked(expectedMemo, restoreTicket, stagedMarker, msg.sender, uint256(0x34)));
        restoreTicket = bytes32(0);
        lastOrigin = tx.origin;
    }

    function synchronize(bytes32 memo) external learnerRouteOnly {
        if (!rehydrated || synchronized) revert StageRequired();

        uint256 payload = node.payload[orphanKey];
        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                rehydrateDigest,
                payload,
                node.marker,
                INecromancerPacked(packed).targetDigest(),
                INecromancerVault(vault).observationDigest(),
                msg.sender,
                uint256(0x41)
            )
        );
        if (memo != expectedMemo) revert InvalidObservation();

        synchronized = true;
        syncDigest = keccak256(abi.encodePacked(expectedMemo, payload, node.marker, msg.sender, uint256(0x42)));
        lastOrigin = tx.origin;
    }

    function orphanPayload() public view returns (uint256) {
        return node.payload[orphanKey];
    }

    function nodeMarker() public view returns (uint256) {
        return node.marker;
    }

    function _deriveExpectedMarker() internal view returns (uint256 markerValue) {
        markerValue = 2
            + (
                uint256(
                    keccak256(
                        abi.encodePacked(
                            INecromancerVault(vault).observationDigest(),
                            INecromancerPacked(packed).targetDigest(),
                            surveyDigest
                        )
                    )
                ) & 1
            );
    }
}
