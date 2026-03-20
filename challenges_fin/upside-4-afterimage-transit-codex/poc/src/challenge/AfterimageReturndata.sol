// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {AfterimageRoute} from "./AfterimageRoute.sol";
import {AfterimageOracleBounded, AfterimageOracleOversize} from "./AfterimageOracle.sol";
import {IAfterimageTransient} from "./AfterimageInterfaces.sol";

contract AfterimageReturndata is AfterimageRoute {
    error OperatorMismatch(address expected, address actual);
    error InvalidPayload();
    error BadTicket();
    error CallFailed();
    error TransientAlreadyBound();

    uint256 private constant _CAP = 0x400;
    uint256 private constant _OVERSIZE_WORDS = 128;

    bytes32 public seed;
    address public shadeModule;
    address public usher;
    uint256 public cap;
    uint256 public oversizeWords;

    AfterimageOracleBounded public boundedOracle;
    AfterimageOracleOversize public oversizeOracle;

    uint256 private captureWindow;
    bytes32 public spoolHash;
    uint256 public expectedReturndataSize;
    bytes32 public wakeFingerprint;
    bytes32 public observedOversizeFingerprint;
    bytes32 public veilGlyph;
    bytes32 public surveyCommit;
    bytes32 public spoolGlyph;
    bytes32 public stagedCopyHash;
    uint256 public stagedCopySize;
    bytes32 public copiedReturndataHash;
    uint256 public copiedReturndataSize;
    bytes32 public lacquerMark;
    bool public sawCapRevert;
    uint256 public oversizeProbeCount;
    uint256 public boundedCaptureCount;
    uint256 public stagedCaptureWords;
    bytes32 public ribbonRoute;

    function initialize(address learner_, bytes32 seed_, address boundedOracle_, address oversizeOracle_) external {
        _initializeRoute(learner_);
        seed = seed_;
        cap = _CAP;
        oversizeWords = _OVERSIZE_WORDS;
        boundedOracle = AfterimageOracleBounded(boundedOracle_);
        oversizeOracle = AfterimageOracleOversize(oversizeOracle_);

        bytes32 oversizeFp = keccak256(abi.encodePacked("AFTER_OVERSIZE_FP", oversizeWords, seed_));
        uint256 words = (uint256(oversizeFp) % 7) + 2;
        bytes memory blob = _buildBlob(words, seed_);
        bytes memory encoded = abi.encode(blob);

        captureWindow = words;
        spoolHash = keccak256(encoded);
        expectedReturndataSize = encoded.length;
        wakeFingerprint = oversizeFp;
    }

    function linkShade(address transient_) external {
        if (shadeModule != address(0)) revert TransientAlreadyBound();
        shadeModule = transient_;
    }

    function liftVeil(bytes32 memo, bytes32 ticket) external learnerRouteOnly {
        _bindOperator();
        if (veilGlyph != bytes32(0) || surveyCommit != bytes32(0)) revert InvalidPayload();

        bytes32 expectedMemo = keccak256(abi.encodePacked(ribbonRoute, seed, usher, "AFTER_SURVEY_OPEN"));
        if (memo != expectedMemo) revert InvalidPayload();

        bytes32 expectedTicket = keccak256(
            abi.encodePacked(seed, learner, usher, ribbonRoute, memo, oversizeProbeCount + 1, "AFTER_SURVEY_OPEN")
        );
        if (ticket != expectedTicket) revert BadTicket();

        veilGlyph = keccak256(abi.encodePacked(ribbonRoute, memo, ticket, usher, address(this)));
    }

    function tasteWake(uint256 words, bytes32 receipt) external learnerRouteOnly {
        _bindOperator();
        if (veilGlyph == bytes32(0) || surveyCommit != bytes32(0)) revert InvalidPayload();
        if (words != oversizeWords) revert InvalidPayload();

        bytes32 expectedReceipt =
            keccak256(abi.encodePacked(veilGlyph, words, usher, address(this), "AFTER_OVERSIZE"));
        if (receipt != expectedReceipt) revert BadTicket();

        oversizeProbeCount += 1;
        bytes32 fp = oversizeOracle.fingerprint(words, seed);
        observedOversizeFingerprint = fp;

        (bool ok,) = address(this).call(abi.encodeCall(this.relayBounce, (uint8(1), words)));
        if (!ok) {
            sawCapRevert = true;
            if (fp != wakeFingerprint) revert InvalidPayload();
        }
        if (!sawCapRevert) revert InvalidPayload();

        surveyCommit =
            keccak256(abi.encodePacked(ribbonRoute, fp, receipt, usher, oversizeProbeCount, sawCapRevert, cap));
    }

    function windSpool(uint256 words, bytes32 memo, bytes32 ticket) external learnerRouteOnly {
        _bindOperator();
        if (
            !sawCapRevert || observedOversizeFingerprint == bytes32(0) || surveyCommit == bytes32(0)
                || spoolGlyph != bytes32(0) || copiedReturndataHash != bytes32(0)
        ) revert InvalidPayload();
        if (words != captureWindow || shadeModule == address(0)) revert InvalidPayload();

        IAfterimageTransient transient_ = IAfterimageTransient(shadeModule);
        if (!transient_.sawVelvet()) revert InvalidPayload();

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(surveyCommit, observedOversizeFingerprint, transient_.ribbonKnot(), cap, words, "AFTER_ARM")
        );
        if (memo != expectedMemo) revert InvalidPayload();

        bytes32 expectedTicket = keccak256(
            abi.encodePacked(
                seed, learner, usher, surveyCommit, words, memo, transient_.successMask(), boundedCaptureCount + 1, "AFTER_ARM"
            )
        );
        if (ticket != expectedTicket) revert BadTicket();

        stagedCaptureWords = words;
        spoolGlyph = keccak256(abi.encodePacked(surveyCommit, memo, ticket, words, usher, transient_.ribbonKnot()));
    }

    function sipSpool(bytes32 receipt) external learnerRouteOnly returns (bytes memory out) {
        _bindOperator();
        if (spoolGlyph == bytes32(0) || stagedCaptureWords == 0 || stagedCopyHash != bytes32(0)) {
            revert InvalidPayload();
        }

        bytes32 expectedReceipt =
            keccak256(abi.encodePacked(spoolGlyph, stagedCaptureWords, usher, address(this), "AFTER_EXEC"));
        if (receipt != expectedReceipt) revert BadTicket();

        out = _boundedCopy(stagedCaptureWords);
        stagedCopyHash = keccak256(out);
        stagedCopySize = out.length;
        spoolGlyph = keccak256(abi.encodePacked(spoolGlyph, stagedCopyHash, stagedCopySize, receipt));
    }

    function lacquerSpool(bytes32 receipt) external learnerRouteOnly {
        _bindOperator();
        if (stagedCopyHash == bytes32(0) || stagedCopySize == 0 || shadeModule == address(0)) revert InvalidPayload();

        IAfterimageTransient transient_ = IAfterimageTransient(shadeModule);
        if (!transient_.lanternPinned()) revert InvalidPayload();

        bytes32 expectedReceipt = keccak256(
            abi.encodePacked(
                spoolGlyph, stagedCopyHash, stagedCopySize, transient_.lanternMark(), usher, address(this), "AFTER_SEAL"
            )
        );
        if (receipt != expectedReceipt) revert BadTicket();

        copiedReturndataHash = stagedCopyHash;
        copiedReturndataSize = stagedCopySize;
        boundedCaptureCount += 1;

        if (
            copiedReturndataHash != spoolHash || copiedReturndataSize != expectedReturndataSize
                || copiedReturndataSize > cap
        ) revert InvalidPayload();

        lacquerMark = keccak256(
            abi.encodePacked(
                spoolGlyph,
                copiedReturndataHash,
                copiedReturndataSize,
                transient_.successMask(),
                receipt,
                boundedCaptureCount
            )
        );

        spoolGlyph = keccak256(
            abi.encodePacked(spoolGlyph, copiedReturndataHash, copiedReturndataSize, receipt, boundedCaptureCount)
        );
        stagedCopyHash = bytes32(0);
        stagedCopySize = 0;
        stagedCaptureWords = 0;
    }

    function relayBounce(uint8 source, uint256 words) external returns (bytes memory out) {
        if (msg.sender != address(this)) revert InvalidPayload();
        if (source != 1) revert InvalidPayload();

        (bool ok,) = address(oversizeOracle).call(abi.encodeCall(AfterimageOracleOversize.blobWords, (words, seed)));
        if (!ok) revert CallFailed();

        uint256 cap_ = cap;
        assembly {
            let size := returndatasize()
            if gt(size, cap_) { revert(0, 0) }
            out := mload(0x40)
            mstore(out, size)
            let dst := add(out, 0x20)
            returndatacopy(dst, 0, size)
            let rounded := and(add(add(size, 0x20), 0x1f), not(0x1f))
            mstore(0x40, add(out, rounded))
        }
    }

    function _boundedCopy(uint256 words) internal returns (bytes memory out) {
        (bool ok,) = address(boundedOracle).call(abi.encodeCall(AfterimageOracleBounded.blobWords, (words, seed)));
        if (!ok) revert CallFailed();

        uint256 cap_ = cap;
        assembly {
            let size := returndatasize()
            if gt(size, cap_) { revert(0, 0) }
            out := mload(0x40)
            mstore(out, size)
            let dst := add(out, 0x20)
            returndatacopy(dst, 0, size)
            let rounded := and(add(add(size, 0x20), 0x1f), not(0x1f))
            mstore(0x40, add(out, rounded))
        }
    }

    function _bindOperator() internal {
        if (usher == address(0)) {
            usher = msg.sender;
            ribbonRoute = keccak256(abi.encodePacked(seed, learner, msg.sender, "AFTER_ROUTE"));
            return;
        }
        if (usher != msg.sender) revert OperatorMismatch(usher, msg.sender);
    }

    function _buildBlob(uint256 words, bytes32 salt) private pure returns (bytes memory out) {
        out = new bytes(words * 32);
        for (uint256 i = 0; i < words; i++) {
            bytes32 chunk = keccak256(abi.encodePacked(salt, i));
            assembly {
                mstore(add(add(out, 0x20), mul(i, 0x20)), chunk)
            }
        }
    }
}
