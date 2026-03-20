// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {AfterimageRoute} from "./AfterimageRoute.sol";
import {AfterimageHarness} from "./AfterimageHarness.sol";
import {IAfterimageReturndata} from "./AfterimageInterfaces.sol";

contract AfterimageTransient is AfterimageRoute {
    error OperatorMismatch(address expected, address actual);
    error InvalidPayload();
    error BadTicket();
    error StickyObservationFailed();
    error RollbackObservationFailed();
    error CleanupObservationFailed();
    error ReturndataAlreadyBound();

    bytes32 public seed;
    AfterimageHarness public harness;
    address public wakeModule;
    address public usher;

    bool public sawVelvet;
    bool public heardEcho;
    bool public lanternPinned;
    bool public lanternSnuffed;
    uint256 public nonce;
    bytes32 public ribbonKnot;
    bytes32 public glassMark;
    bytes32 public echoMark;
    bytes32 public lanternMark;
    bytes32 public nightMark;
    uint8 public successMask;
    bytes32 public ribbonRoute;

    constructor(address learner_, bytes32 seed_) {
        _initializeRoute(learner_);
        seed = seed_;
        harness = new AfterimageHarness(address(this));
    }

    function linkWake(address returndata_) external {
        if (wakeModule != address(0)) revert ReturndataAlreadyBound();
        wakeModule = returndata_;
    }

    function tieRibbon(bytes32 binder, bytes32 ticket) external learnerRouteOnly {
        _bindOperator();
        if (ribbonKnot != bytes32(0)) revert InvalidPayload();

        bytes32 expectedBinder = keccak256(abi.encodePacked(ribbonRoute, seed, usher, "TRANSIENT_BIND"));
        if (binder != expectedBinder) revert InvalidPayload();

        bytes32 expectedTicket =
            keccak256(abi.encodePacked(seed, learner, usher, ribbonRoute, binder, nonce + 1, "TRANSIENT_BIND"));
        if (ticket != expectedTicket) revert BadTicket();

        nonce += 1;
        ribbonKnot = keccak256(abi.encodePacked(ribbonRoute, binder, ticket, nonce, address(this)));
    }

    function pressGlass(bytes32 receipt) external learnerRouteOnly {
        _bindOperator();
        if (ribbonKnot == bytes32(0) || glassMark != bytes32(0) || wakeModule == address(0)) revert InvalidPayload();

        bytes32 expectedReceipt = keccak256(
            abi.encodePacked(ribbonKnot, IAfterimageReturndata(wakeModule).veilGlyph(), usher, address(this), "HOLD_DRAFT")
        );
        if (receipt != expectedReceipt) revert BadTicket();

        harness.openDraft();
        bool locked = harness.draftOpen();
        harness.clearDraft();
        if (!locked) revert StickyObservationFailed();

        sawVelvet = true;
        successMask |= 0x01;
        nonce += 1;
        glassMark = keccak256(abi.encodePacked(ribbonKnot, receipt, nonce, successMask));
        ribbonKnot = keccak256(abi.encodePacked(ribbonKnot, glassMark));
    }

    function echoGlass(bytes32 memo, bytes32 ticket) external learnerRouteOnly {
        _bindOperator();
        if (glassMark == bytes32(0) || echoMark != bytes32(0) || wakeModule == address(0)) revert InvalidPayload();

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(ribbonKnot, IAfterimageReturndata(wakeModule).surveyCommit(), successMask, "ROLLBACK_PROOF")
        );
        if (memo != expectedMemo) revert InvalidPayload();

        uint256 nextNonce = nonce + 1;
        bytes32 expectedTicket = keccak256(
            abi.encodePacked(seed, learner, usher, ribbonRoute, memo, ribbonKnot, successMask, nextNonce, "ROLLBACK_PROOF")
        );
        if (ticket != expectedTicket) revert BadTicket();

        (bool ok,) = address(harness).call(abi.encodeCall(AfterimageHarness.openThenAbort, ()));
        bool lockedAfterRevert = harness.draftOpen();
        if (ok || lockedAfterRevert) revert RollbackObservationFailed();

        heardEcho = true;
        successMask |= 0x02;
        nonce = nextNonce;
        echoMark = keccak256(abi.encodePacked(ribbonKnot, memo, ticket, nonce, successMask));
        ribbonKnot = keccak256(abi.encodePacked(ribbonKnot, echoMark));
    }

    function pinLantern(bytes32 memo, bytes32 ticket) external learnerRouteOnly {
        _bindOperator();
        if (!sawVelvet || !heardEcho || lanternPinned || echoMark == bytes32(0) || wakeModule == address(0)) {
            revert InvalidPayload();
        }

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(ribbonKnot, IAfterimageReturndata(wakeModule).wakeFingerprint(), successMask, "ARM_CLEANUP")
        );
        if (memo != expectedMemo) revert InvalidPayload();

        uint256 nextNonce = nonce + 1;
        bytes32 expectedTicket = keccak256(
            abi.encodePacked(seed, learner, usher, ribbonRoute, memo, ribbonKnot, successMask, nextNonce, "ARM_CLEANUP")
        );
        if (ticket != expectedTicket) revert BadTicket();

        harness.openDraft();
        if (!harness.draftOpen()) revert CleanupObservationFailed();
        harness.clearDraft();

        lanternPinned = true;
        successMask |= 0x04;
        nonce = nextNonce;
        lanternMark = keccak256(abi.encodePacked(ribbonKnot, memo, ticket, nonce, successMask));
        ribbonKnot = keccak256(abi.encodePacked(ribbonKnot, lanternMark));
    }

    function snuffLantern(bytes32 receipt) external learnerRouteOnly {
        _bindOperator();
        if (!lanternPinned || lanternSnuffed || wakeModule == address(0)) revert InvalidPayload();

        bytes32 expectedReceipt = keccak256(
            abi.encodePacked(
                ribbonKnot, IAfterimageReturndata(wakeModule).spoolGlyph(), successMask, usher, address(this), "EXECUTE_CLEANUP"
            )
        );
        if (receipt != expectedReceipt) revert BadTicket();

        harness.openThenSettle();
        if (harness.draftOpen()) revert CleanupObservationFailed();

        lanternSnuffed = true;
        successMask |= 0x08;
        nonce += 1;
        ribbonKnot = keccak256(abi.encodePacked(ribbonKnot, receipt, nonce, successMask));
    }

    function nameNight(bytes32 receipt) external learnerRouteOnly {
        _bindOperator();
        if (successMask != 0x0F || !lanternSnuffed || wakeModule == address(0)) revert InvalidPayload();

        IAfterimageReturndata returndata_ = IAfterimageReturndata(wakeModule);
        if (returndata_.copiedReturndataHash() == bytes32(0) || returndata_.lacquerMark() == bytes32(0)) revert InvalidPayload();

        bytes32 expectedReceipt =
            keccak256(abi.encodePacked(ribbonKnot, returndata_.lacquerMark(), ribbonRoute, nonce + 1, "SEAL_LIFECYCLE"));
        if (receipt != expectedReceipt) revert BadTicket();

        nonce += 1;
        nightMark = keccak256(
            abi.encodePacked(
                ribbonKnot, receipt, nonce, successMask, returndata_.copiedReturndataHash(), returndata_.copiedReturndataSize()
            )
        );
        ribbonKnot = keccak256(abi.encodePacked(ribbonKnot, nightMark));
    }

    function _bindOperator() internal {
        if (usher == address(0)) {
            usher = msg.sender;
            ribbonRoute = keccak256(abi.encodePacked(seed, learner, msg.sender, "TRANSIENT_ROUTE"));
            return;
        }
        if (usher != msg.sender) revert OperatorMismatch(usher, msg.sender);
    }
}
