// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IChallenge {
    function register() external;
    function solve() external returns (address learner, bool solved, bytes32 hash);
    function isSolved() external view returns (bool);
    function returndataByLearner(address learner) external view returns (address);
    function transientByLearner(address learner) external view returns (address);
}

interface IReturndata {
    function learner() external view returns (address);
    function seed() external view returns (bytes32);
    function usher() external view returns (address);
    function shadeModule() external view returns (address);
    function cap() external view returns (uint256);
    function oversizeWords() external view returns (uint256);
    function wakeFingerprint() external view returns (bytes32);
    function observedOversizeFingerprint() external view returns (bytes32);
    function veilGlyph() external view returns (bytes32);
    function surveyCommit() external view returns (bytes32);
    function spoolGlyph() external view returns (bytes32);
    function stagedCopyHash() external view returns (bytes32);
    function stagedCopySize() external view returns (uint256);
    function copiedReturndataHash() external view returns (bytes32);
    function copiedReturndataSize() external view returns (uint256);
    function lacquerMark() external view returns (bytes32);
    function sawCapRevert() external view returns (bool);
    function oversizeProbeCount() external view returns (uint256);
    function boundedCaptureCount() external view returns (uint256);
    function stagedCaptureWords() external view returns (uint256);
    function ribbonRoute() external view returns (bytes32);
    function spoolHash() external view returns (bytes32);
    function expectedReturndataSize() external view returns (uint256);

    function liftVeil(bytes32 memo, bytes32 ticket) external;
    function tasteWake(uint256 words, bytes32 receipt) external;
    function windSpool(uint256 words, bytes32 memo, bytes32 ticket) external;
    function sipSpool(bytes32 receipt) external returns (bytes memory out);
    function lacquerSpool(bytes32 receipt) external;
}

interface ITransient {
    function learner() external view returns (address);
    function seed() external view returns (bytes32);
    function usher() external view returns (address);
    function wakeModule() external view returns (address);
    function sawVelvet() external view returns (bool);
    function heardEcho() external view returns (bool);
    function lanternPinned() external view returns (bool);
    function lanternSnuffed() external view returns (bool);
    function nonce() external view returns (uint256);
    function ribbonKnot() external view returns (bytes32);
    function glassMark() external view returns (bytes32);
    function echoMark() external view returns (bytes32);
    function lanternMark() external view returns (bytes32);
    function nightMark() external view returns (bytes32);
    function successMask() external view returns (uint8);
    function ribbonRoute() external view returns (bytes32);

    function tieRibbon(bytes32 binder, bytes32 ticket) external;
    function pressGlass(bytes32 receipt) external;
    function echoGlass(bytes32 memo, bytes32 ticket) external;
    function pinLantern(bytes32 memo, bytes32 ticket) external;
    function snuffLantern(bytes32 receipt) external;
    function nameNight(bytes32 receipt) external;
}

contract Solve {
    address public immutable challengeAddr;
    IReturndata public immutable rd;
    ITransient public immutable tr;

    constructor(address _challenge, address _rd, address _tr) {
        challengeAddr = _challenge;
        rd = IReturndata(_rd);
        tr = ITransient(_tr);
    }

    function exploit() external {
        _phase1();
        _phase2();
        IChallenge(challengeAddr).solve();
    }

    /// Steps 1-4: tie ribbon, lift veil, press glass, taste wake
    function _phase1() internal {
        address solver = address(this);
        bytes32 seed = rd.seed();
        address learner = rd.learner();

        // Step 1: tr.tieRibbon
        bytes32 ribbonRoute_tr = keccak256(abi.encodePacked(seed, learner, solver, "TRANSIENT_ROUTE"));
        bytes32 binder = keccak256(abi.encodePacked(ribbonRoute_tr, seed, solver, "TRANSIENT_BIND"));
        bytes32 ticket1 = keccak256(abi.encodePacked(seed, learner, solver, ribbonRoute_tr, binder, uint256(1), "TRANSIENT_BIND"));
        tr.tieRibbon(binder, ticket1);

        // Step 2: rd.liftVeil
        bytes32 ribbonRoute_rd = keccak256(abi.encodePacked(seed, learner, solver, "AFTER_ROUTE"));
        bytes32 memo2 = keccak256(abi.encodePacked(ribbonRoute_rd, seed, solver, "AFTER_SURVEY_OPEN"));
        bytes32 ticket2 = keccak256(abi.encodePacked(seed, learner, solver, ribbonRoute_rd, memo2, uint256(1), "AFTER_SURVEY_OPEN"));
        rd.liftVeil(memo2, ticket2);

        // Step 3: tr.pressGlass
        bytes32 receipt3 = keccak256(abi.encodePacked(tr.ribbonKnot(), rd.veilGlyph(), solver, address(tr), "HOLD_DRAFT"));
        tr.pressGlass(receipt3);

        // Step 4: rd.tasteWake
        uint256 oversizeWords = rd.oversizeWords();
        bytes32 receipt4 = keccak256(abi.encodePacked(rd.veilGlyph(), oversizeWords, solver, address(rd), "AFTER_OVERSIZE"));
        rd.tasteWake(oversizeWords, receipt4);
    }

    /// Steps 5-11: echo glass, pin lantern, wind spool, sip spool, lacquer spool, snuff lantern, name night
    function _phase2() internal {
        address solver = address(this);
        bytes32 seed = rd.seed();
        address learner = rd.learner();
        bytes32 ribbonRoute_tr = tr.ribbonRoute();

        // Step 5: tr.echoGlass
        {
            bytes32 ribbonKnot = tr.ribbonKnot();
            bytes32 surveyCommit = rd.surveyCommit();
            uint8 successMask = tr.successMask();
            uint256 nonce_tr = tr.nonce();
            bytes32 memo5 = keccak256(abi.encodePacked(ribbonKnot, surveyCommit, successMask, "ROLLBACK_PROOF"));
            bytes32 ticket5 = keccak256(abi.encodePacked(seed, learner, solver, ribbonRoute_tr, memo5, ribbonKnot, successMask, nonce_tr + 1, "ROLLBACK_PROOF"));
            tr.echoGlass(memo5, ticket5);
        }

        // Step 6: tr.pinLantern
        {
            bytes32 ribbonKnot = tr.ribbonKnot();
            uint8 successMask = tr.successMask();
            uint256 nonce_tr = tr.nonce();
            bytes32 wakeFingerprint = rd.wakeFingerprint();
            bytes32 memo6 = keccak256(abi.encodePacked(ribbonKnot, wakeFingerprint, successMask, "ARM_CLEANUP"));
            bytes32 ticket6 = keccak256(abi.encodePacked(seed, learner, solver, ribbonRoute_tr, memo6, ribbonKnot, successMask, nonce_tr + 1, "ARM_CLEANUP"));
            tr.pinLantern(memo6, ticket6);
        }

        // Step 7: rd.windSpool
        {
            bytes32 surveyCommit = rd.surveyCommit();
            bytes32 observedFp = rd.observedOversizeFingerprint();
            uint256 cap = rd.cap();
            uint256 captureWindow = (uint256(keccak256(abi.encodePacked("AFTER_OVERSIZE_FP", rd.oversizeWords(), seed))) % 7) + 2;
            bytes32 ribbonKnot = tr.ribbonKnot();
            uint8 successMask = tr.successMask();
            bytes32 memo7 = keccak256(abi.encodePacked(surveyCommit, observedFp, ribbonKnot, cap, captureWindow, "AFTER_ARM"));
            bytes32 ticket7 = keccak256(abi.encodePacked(seed, learner, solver, surveyCommit, captureWindow, memo7, successMask, rd.boundedCaptureCount() + 1, "AFTER_ARM"));
            rd.windSpool(captureWindow, memo7, ticket7);
        }

        // Step 8: rd.sipSpool
        {
            uint256 captureWindow = rd.stagedCaptureWords();
            bytes32 spoolGlyph = rd.spoolGlyph();
            bytes32 receipt8 = keccak256(abi.encodePacked(spoolGlyph, captureWindow, solver, address(rd), "AFTER_EXEC"));
            rd.sipSpool(receipt8);
        }

        // Step 9: rd.lacquerSpool
        {
            bytes32 spoolGlyph = rd.spoolGlyph();
            bytes32 stagedCopyHash = rd.stagedCopyHash();
            uint256 stagedCopySize = rd.stagedCopySize();
            bytes32 lanternMark = tr.lanternMark();
            bytes32 receipt9 = keccak256(abi.encodePacked(spoolGlyph, stagedCopyHash, stagedCopySize, lanternMark, solver, address(rd), "AFTER_SEAL"));
            rd.lacquerSpool(receipt9);
        }

        // Step 10: tr.snuffLantern
        {
            bytes32 ribbonKnot = tr.ribbonKnot();
            bytes32 spoolGlyph = rd.spoolGlyph();
            uint8 successMask = tr.successMask();
            bytes32 receipt10 = keccak256(abi.encodePacked(ribbonKnot, spoolGlyph, successMask, solver, address(tr), "EXECUTE_CLEANUP"));
            tr.snuffLantern(receipt10);
        }

        // Step 11: tr.nameNight
        {
            bytes32 ribbonKnot = tr.ribbonKnot();
            bytes32 lacquerMark = rd.lacquerMark();
            uint256 nonce_tr = tr.nonce();
            bytes32 receipt11 = keccak256(abi.encodePacked(ribbonKnot, lacquerMark, ribbonRoute_tr, nonce_tr + 1, "SEAL_LIFECYCLE"));
            tr.nameNight(receipt11);
        }
    }
}
