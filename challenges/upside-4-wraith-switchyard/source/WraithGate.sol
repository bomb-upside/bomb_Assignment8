// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {WraithRoute} from "./WraithRoute.sol";
import {IWraithSurvey, IWraithContextProxy} from "./WraithInterfaces.sol";

contract WraithGate is WraithRoute {
    error StageRequired();
    error InvalidMemo();
    error InvalidCursor();
    error InvalidCourier();

    bytes32 public seed;
    address public survey;
    address public proxy;

    bool public surveyFailed;
    bool public bound;
    bool public constructorPassed;
    bool public windowSealed;

    bytes32 public openDigest;
    bytes32 public windowMarker;
    bytes32 public stagedCursor;
    bytes32 public windowDigest;
    address public courier;
    uint256 public entrySize;
    uint8 public windowNibble;
    address public lastOrigin;

    function initialize(address learner_, bytes32 seed_, address survey_, address proxy_) external {
        _initializeRoute(learner_);
        seed = seed_;
        survey = survey_;
        proxy = proxy_;
    }

    function openWindow(bytes32 lens) external learnerRouteOnly returns (bytes32 digest, bytes32 maskedMarker) {
        if (!IWraithSurvey(survey).dispatchComplete() || !IWraithContextProxy(proxy).usedDelegatePath()) {
            revert StageRequired();
        }

        digest = keccak256(
            abi.encodePacked(
                seed,
                lens,
                tx.origin,
                msg.sender,
                msg.sender.codehash,
                IWraithSurvey(survey).dispatchDigest(),
                IWraithContextProxy(proxy).contextDigest()
            )
        );
        uint8 nibble = uint8(uint256(keccak256(abi.encodePacked(digest, address(this), "WRAITH_WINDOW"))) & 0x0F);
        bytes32 ticket = keccak256(abi.encodePacked(digest, nibble, address(this), "WRAITH_TICKET"));
        maskedMarker = keccak256(abi.encodePacked(ticket, digest, address(this), "WRAITH_MASK"));

        openDigest = digest;
        windowMarker = maskedMarker;
        windowNibble = nibble;
        bound = false;
        constructorPassed = false;
        windowSealed = false;
        courier = address(0);
        entrySize = 0;
        stagedCursor = bytes32(0);
        windowDigest = bytes32(0);
        surveyFailed = false;

        (bool ok,) = address(this).call(abi.encodeCall(this.finalizeWindow, (bytes32(0), bytes32(0))));
        if (!ok) {
            surveyFailed = true;
        }
        lastOrigin = tx.origin;
    }

    function bindCourier(address predictedCourier, bytes32 memo) external learnerRouteOnly {
        if (openDigest == bytes32(0) || windowMarker == bytes32(0) || !surveyFailed) revert StageRequired();
        if (predictedCourier == address(0) || predictedCourier.code.length != 0) revert InvalidCourier();

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                openDigest,
                windowMarker,
                predictedCourier,
                IWraithSurvey(survey).dispatchDigest(),
                IWraithContextProxy(proxy).contextDigest(),
                tx.origin,
                msg.sender,
                "WRAITH_BIND"
            )
        );
        if (memo != expectedMemo) revert InvalidMemo();

        bound = true;
        courier = predictedCourier;
        entrySize = type(uint256).max;
        lastOrigin = tx.origin;
    }

    function stageCursor(bytes32 cursor, bytes32 memo) external learnerRouteOnly {
        if (!bound || courier == address(0)) revert StageRequired();

        bytes32 expectedCursor = keccak256(
            abi.encodePacked(
                openDigest,
                windowMarker,
                IWraithSurvey(survey).dispatchDigest(),
                IWraithContextProxy(proxy).contextDigest(),
                address(this),
                tx.origin
            )
        );
        if (cursor != expectedCursor) revert InvalidCursor();

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(openDigest, windowMarker, courier, cursor, msg.sender, "WRAITH_CURSOR")
        );
        if (memo != expectedMemo) revert InvalidMemo();

        stagedCursor = cursor;
        lastOrigin = tx.origin;
    }

    function finalizeWindow(bytes32 seal, bytes32 cursor) external {
        if (tx.origin != learner) revert LearnerOriginOnly(learner, tx.origin);
        if (!bound || openDigest == bytes32(0) || courier == address(0)) revert StageRequired();
        if (msg.sender == tx.origin || msg.sender.code.length != 0) revert StageRequired();
        if (msg.sender != courier || cursor != stagedCursor) revert InvalidCourier();

        bytes32 ticket = keccak256(abi.encodePacked(openDigest, windowNibble, address(this), "WRAITH_TICKET"));
        if (keccak256(abi.encodePacked(ticket, openDigest, address(this), "WRAITH_MASK")) != windowMarker) revert InvalidMemo();
        if (seal != keccak256(abi.encodePacked(cursor, msg.sender, windowMarker))) revert InvalidMemo();

        entrySize = msg.sender.code.length;
        constructorPassed = true;
    }

    function sealWindow(bytes32 memo) external learnerRouteOnly returns (bytes32 digest) {
        if (!bound || !constructorPassed || courier == address(0) || courier.code.length == 0 || entrySize != 0) {
            revert StageRequired();
        }

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                openDigest,
                windowMarker,
                courier,
                stagedCursor,
                IWraithSurvey(survey).dispatchDigest(),
                IWraithContextProxy(proxy).contextDigest(),
                msg.sender,
                "WRAITH_SEAL"
            )
        );
        if (memo != expectedMemo) revert InvalidMemo();

        windowSealed = true;
        windowDigest = keccak256(
            abi.encodePacked(expectedMemo, openDigest, windowMarker, courier, stagedCursor, msg.sender, "WRAITH_DONE")
        );
        lastOrigin = tx.origin;
        return windowDigest;
    }
}

contract WraithCourier {
    constructor(address gate, bytes32 maskedMarker, bytes32 cursor) {
        bytes32 seal = keccak256(abi.encodePacked(cursor, address(this), maskedMarker));
        WraithGate(gate).finalizeWindow(seal, cursor);
    }
}
