// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "forge-std/Test.sol";

// ─────────────────────────── Interfaces ───────────────────────────

interface IChallenge {
    function register() external;
    function solve() external returns (address learner, bool solved, bytes32 hash);
    function isSolved(address learner) external view returns (bool);
    function returndataByLearner(address learner) external view returns (address);
    function transientByLearner(address learner) external view returns (address);
    function isRegistered(address learner) external view returns (bool);
    function isInitialized(address learner) external view returns (bool);
}

interface IAfterimageReturndata {
    function seed() external view returns (bytes32);
    function wakeFingerprint() external view returns (bytes32);
    function veilGlyph() external view returns (bytes32);
    function surveyCommit() external view returns (bytes32);
    function spoolGlyph() external view returns (bytes32);
    function stagedCopyHash() external view returns (bytes32);
    function stagedCopySize() external view returns (uint256);
    function copiedReturndataHash() external view returns (bytes32);
    function copiedReturndataSize() external view returns (uint256);
    function lacquerMark() external view returns (bytes32);
    function observedOversizeFingerprint() external view returns (bytes32);
    function oversizeProbeCount() external view returns (uint256);
    function boundedCaptureCount() external view returns (uint256);
    function cap() external view returns (uint256);
    function liftVeil(bytes32 memo, bytes32 ticket) external;
    function tasteWake(uint256 words, bytes32 receipt) external;
    function windSpool(uint256 words, bytes32 memo, bytes32 ticket) external;
    function sipSpool(bytes32 receipt) external returns (bytes memory out);
    function lacquerSpool(bytes32 receipt) external;
}

interface IAfterimageTransient {
    function seed() external view returns (bytes32);
    function ribbonKnot() external view returns (bytes32);
    function glassMark() external view returns (bytes32);
    function echoMark() external view returns (bytes32);
    function lanternMark() external view returns (bytes32);
    function nightMark() external view returns (bytes32);
    function successMask() external view returns (uint8);
    function nonce() external view returns (uint256);
    function tieRibbon(bytes32 binder, bytes32 ticket) external;
    function pressGlass(bytes32 receipt) external;
    function echoGlass(bytes32 memo, bytes32 ticket) external;
    function pinLantern(bytes32 memo, bytes32 ticket) external;
    function snuffLantern(bytes32 receipt) external;
    function nameNight(bytes32 receipt) external;
}

// ─────────────────────────── State struct ───────────────────────────

struct ExecState {
    bytes32 seed;
    address learner;
    address usherAddr;
    address wakeAddr;
    address shadeAddr;
    bytes32 T_ribbonRoute;
    bytes32 R_ribbonRoute;
    bytes32 ribbonKnot;
    bytes32 veilGlyph;
    bytes32 fp;
    bytes32 surveyCommit;
    bytes32 lanternMark;
    bytes32 spoolGlyph;
    bytes32 stagedCopyHash;
    uint256 stagedCopySize;
    uint256 captureWindow;
    uint256 cap;
}

// ─────────────────────────── Usher contract ───────────────────────────

contract Usher {
    IAfterimageReturndata public immutable wake;
    IAfterimageTransient public immutable shade;

    constructor(address wake_, address shade_) {
        wake = IAfterimageReturndata(wake_);
        shade = IAfterimageTransient(shade_);
    }

    function execute() external {
        ExecState memory s;
        s.seed = shade.seed();
        s.learner = tx.origin;
        s.usherAddr = address(this);
        s.wakeAddr = address(wake);
        s.shadeAddr = address(shade);

        s.T_ribbonRoute = keccak256(abi.encodePacked(s.seed, s.learner, s.usherAddr, "TRANSIENT_ROUTE"));
        s.R_ribbonRoute = keccak256(abi.encodePacked(s.seed, s.learner, s.usherAddr, "AFTER_ROUTE"));

        _step1(s);
        _step2(s);
        _step3(s);
        _step4(s);
        _step5(s);
        _step6(s);
        _step7(s);
        _step8(s);
        _step9(s);
        _step10(s);
        _step11(s);
    }

    // Step 1: tieRibbon
    function _step1(ExecState memory s) internal {
        bytes32 binder = keccak256(abi.encodePacked(s.T_ribbonRoute, s.seed, s.usherAddr, "TRANSIENT_BIND"));
        bytes32 ticket = keccak256(abi.encodePacked(s.seed, s.learner, s.usherAddr, s.T_ribbonRoute, binder, uint256(1), "TRANSIENT_BIND"));
        shade.tieRibbon(binder, ticket);
        s.ribbonKnot = keccak256(abi.encodePacked(s.T_ribbonRoute, binder, ticket, uint256(1), s.shadeAddr));
    }

    // Step 2: liftVeil
    function _step2(ExecState memory s) internal {
        bytes32 memo = keccak256(abi.encodePacked(s.R_ribbonRoute, s.seed, s.usherAddr, "AFTER_SURVEY_OPEN"));
        bytes32 ticket = keccak256(abi.encodePacked(s.seed, s.learner, s.usherAddr, s.R_ribbonRoute, memo, uint256(1), "AFTER_SURVEY_OPEN"));
        wake.liftVeil(memo, ticket);
        s.veilGlyph = keccak256(abi.encodePacked(s.R_ribbonRoute, memo, ticket, s.usherAddr, s.wakeAddr));
    }

    // Step 3: pressGlass
    function _step3(ExecState memory s) internal {
        bytes32 receipt = keccak256(abi.encodePacked(s.ribbonKnot, s.veilGlyph, s.usherAddr, s.shadeAddr, "HOLD_DRAFT"));
        shade.pressGlass(receipt);
        bytes32 glassMark = keccak256(abi.encodePacked(s.ribbonKnot, receipt, uint256(2), uint8(0x01)));
        s.ribbonKnot = keccak256(abi.encodePacked(s.ribbonKnot, glassMark));
    }

    // Step 4: tasteWake
    function _step4(ExecState memory s) internal {
        uint256 oversizeWords = 128;
        bytes32 receipt = keccak256(abi.encodePacked(s.veilGlyph, oversizeWords, s.usherAddr, s.wakeAddr, "AFTER_OVERSIZE"));
        wake.tasteWake(oversizeWords, receipt);
        s.fp = wake.wakeFingerprint();
        s.cap = wake.cap();
        s.surveyCommit = keccak256(abi.encodePacked(s.R_ribbonRoute, s.fp, receipt, s.usherAddr, uint256(1), true, s.cap));
        s.captureWindow = (uint256(s.fp) % 7) + 2;
    }

    // Step 5: echoGlass
    function _step5(ExecState memory s) internal {
        bytes32 memo = keccak256(abi.encodePacked(s.ribbonKnot, s.surveyCommit, uint8(0x01), "ROLLBACK_PROOF"));
        bytes32 ticket = keccak256(abi.encodePacked(s.seed, s.learner, s.usherAddr, s.T_ribbonRoute, memo, s.ribbonKnot, uint8(0x01), uint256(3), "ROLLBACK_PROOF"));
        shade.echoGlass(memo, ticket);
        bytes32 echoMark = keccak256(abi.encodePacked(s.ribbonKnot, memo, ticket, uint256(3), uint8(0x03)));
        s.ribbonKnot = keccak256(abi.encodePacked(s.ribbonKnot, echoMark));
    }

    // Step 6: pinLantern
    function _step6(ExecState memory s) internal {
        bytes32 memo = keccak256(abi.encodePacked(s.ribbonKnot, s.fp, uint8(0x03), "ARM_CLEANUP"));
        bytes32 ticket = keccak256(abi.encodePacked(s.seed, s.learner, s.usherAddr, s.T_ribbonRoute, memo, s.ribbonKnot, uint8(0x03), uint256(4), "ARM_CLEANUP"));
        shade.pinLantern(memo, ticket);
        s.lanternMark = keccak256(abi.encodePacked(s.ribbonKnot, memo, ticket, uint256(4), uint8(0x07)));
        s.ribbonKnot = keccak256(abi.encodePacked(s.ribbonKnot, s.lanternMark));
    }

    // Step 7: windSpool
    function _step7(ExecState memory s) internal {
        bytes32 memo = keccak256(abi.encodePacked(s.surveyCommit, s.fp, s.ribbonKnot, s.cap, s.captureWindow, "AFTER_ARM"));
        bytes32 ticket = keccak256(abi.encodePacked(s.seed, s.learner, s.usherAddr, s.surveyCommit, s.captureWindow, memo, uint8(0x07), uint256(1), "AFTER_ARM"));
        wake.windSpool(s.captureWindow, memo, ticket);
        s.spoolGlyph = keccak256(abi.encodePacked(s.surveyCommit, memo, ticket, s.captureWindow, s.usherAddr, s.ribbonKnot));
    }

    // Step 8: sipSpool
    function _step8(ExecState memory s) internal {
        bytes32 receipt = keccak256(abi.encodePacked(s.spoolGlyph, s.captureWindow, s.usherAddr, s.wakeAddr, "AFTER_EXEC"));
        wake.sipSpool(receipt);
        s.stagedCopyHash = wake.stagedCopyHash();
        s.stagedCopySize = wake.stagedCopySize();
        s.spoolGlyph = keccak256(abi.encodePacked(s.spoolGlyph, s.stagedCopyHash, s.stagedCopySize, receipt));
    }

    // Step 9: snuffLantern
    function _step9(ExecState memory s) internal {
        bytes32 receipt = keccak256(abi.encodePacked(s.ribbonKnot, s.spoolGlyph, uint8(0x07), s.usherAddr, s.shadeAddr, "EXECUTE_CLEANUP"));
        shade.snuffLantern(receipt);
        s.ribbonKnot = keccak256(abi.encodePacked(s.ribbonKnot, receipt, uint256(5), uint8(0x0F)));
    }

    // Step 10: lacquerSpool
    function _step10(ExecState memory s) internal {
        bytes32 receipt = keccak256(abi.encodePacked(s.spoolGlyph, s.stagedCopyHash, s.stagedCopySize, s.lanternMark, s.usherAddr, s.wakeAddr, "AFTER_SEAL"));
        wake.lacquerSpool(receipt);
        // lacquerMark uses transient_.successMask() = 0x0F (after snuffLantern)
        s.spoolGlyph = wake.spoolGlyph(); // read back after update in lacquerSpool
    }

    // Step 11: nameNight
    function _step11(ExecState memory s) internal {
        bytes32 lacquerMark = wake.lacquerMark();
        bytes32 receipt = keccak256(abi.encodePacked(s.ribbonKnot, lacquerMark, s.T_ribbonRoute, uint256(6), "SEAL_LIFECYCLE"));
        shade.nameNight(receipt);
    }

    function _buildBlob(uint256 words, bytes32 salt) internal pure returns (bytes memory out) {
        out = new bytes(words * 32);
        for (uint256 i = 0; i < words; i++) {
            bytes32 chunk = keccak256(abi.encodePacked(salt, i));
            assembly { mstore(add(add(out, 0x20), mul(i, 0x20)), chunk) }
        }
    }
}

// ─────────────────────────── Test ───────────────────────────

contract SolveTest is Test {
    IChallenge challenge;
    address learner;

    function setUp() public {
        vm.createSelectFork(vm.envString("RPC_URL"));
        challenge = IChallenge(vm.envAddress("CONTRACT_ADDRESS"));
        learner = vm.envAddress("USER_ADDRESS");
    }

    function testExploit() public {
        vm.startPrank(learner, learner);

        // Register
        challenge.register();

        // Get module addresses
        address wakeModule = challenge.returndataByLearner(learner);
        address shadeModule = challenge.transientByLearner(learner);

        // Deploy usher
        Usher usher = new Usher(wakeModule, shadeModule);

        // Execute 11-step protocol
        usher.execute();

        // Solve
        challenge.solve();

        vm.stopPrank();

        assertTrue(challenge.isSolved(learner), "challenge not solved");
    }
}
