// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";

// ── Interfaces ───────────────────────────────────────────────────────────────

interface IChallenge {
    function register() external;
    function solve() external returns (address, bool, bytes32);
    function isSolved() external view returns (bool);
    function seedByLearner(address) external view returns (bytes32);
    function envelopeByLearner(address) external view returns (address);
    function programByLearner(address) external view returns (address);
    function reservationByLearner(address) external view returns (address);
}

interface IEnvelope {
    function surveyArtifact(bytes32 binder) external returns (bytes32);
    function stageCreation(bytes32 creationHash, bytes32 memo, bytes32 ticket) external;
    function deployArtifact(bytes memory creationCode, bytes32 receipt) external returns (address);
    function armReview(bytes32 memo, bytes32 ticket) external;
    function samplePrimary(bytes32 receipt) external;
    function sampleMirror(bytes32 receipt) external;
    function consolidateEnvelope(bytes32 receipt) external;
    function surveyNote() external view returns (bytes32);
    function stateAnchor() external view returns (bytes32);
    function deployedArtifact() external view returns (address);
    function artifactCodehash() external view returns (bytes32);
    function reviewAnchor() external view returns (bytes32);
    function primarySigil() external view returns (bytes32);
    function secondarySigil() external view returns (bytes32);
}

interface IProgram {
    function surveyProgram(bytes32 binder) external returns (bytes32);
    function stageRuntime(bytes32 runtimeHash, bytes32 memo, bytes32 ticket) external;
    function deployRuntime(bytes memory runtimeCode, bytes32 receipt) external returns (address);
    function openObservation(bytes32 memo, bytes32 ticket) external;
    function captureMirror(bytes32 receipt) external;
    function finalizeProgram(bytes32 receipt) external;
    function surveyNote() external view returns (bytes32);
    function stateAnchor() external view returns (bytes32);
    function deployedRuntime() external view returns (address);
    function runtimeCodehash() external view returns (bytes32);
    function observeAnchor() external view returns (bytes32);
    function observedMask() external view returns (bytes32);
    function anchorA() external view returns (bytes32);
    function anchorB() external view returns (bytes32);
}

interface IReservation {
    function surveyManifest(bytes32 binder) external returns (bytes32);
    function stageReservation(
        bytes32 userSalt, address predictedAddress, bytes32 initHash, bytes32 memo, bytes32 ticket
    ) external;
    function confirmPrediction(bytes32 receipt) external;
    function deployReserved(bytes memory creationCode, bytes32 receipt) external returns (address);
    function reviewPrimary(bytes32 receipt) external;
    function reviewMirror(bytes32 receipt) external;
    function finalizeReservation(bytes32 receipt) external;
    function surveyNote() external view returns (bytes32);
    function stateAnchor() external view returns (bytes32);
    function predictionAnchor() external view returns (bytes32);
    function deployedRuntime() external view returns (address);
    function reviewAnchor() external view returns (bytes32);
    function primaryProbe() external view returns (bytes32);
    function secondaryProbe() external view returns (bytes32);
}

// ── Probe contracts ──────────────────────────────────────────────────────────

/// @notice Envelope artifact: keccak-hash responder (no opcode restriction, ≤1024 bytes)
/// probe(primarySigil)   → keccak256(probeWord, surveyNote, 0x11)
/// probe(secondarySigil) → keccak256(probeWord, surveyNote, 0x22)
/// probe(joinedSigil)    → keccak256(probeWord, surveyNote, 0x33)
contract EnvelopeArtifact {
    bytes32 private immutable _surveyNote;
    bytes32 private immutable _primarySigil;
    bytes32 private immutable _secondarySigil;

    constructor(bytes32 surveyNote_, bytes32 primarySigil_, bytes32 secondarySigil_) {
        _surveyNote     = surveyNote_;
        _primarySigil   = primarySigil_;
        _secondarySigil = secondarySigil_;
    }

    fallback() external {
        bytes32 probeWord;
        assembly { probeWord := calldataload(0) }
        bytes32 sn = _surveyNote;
        bytes32 p  = _primarySigil;
        bytes32 s  = _secondarySigil;
        bytes32 result;
        if (probeWord == p) {
            result = keccak256(abi.encodePacked(probeWord, sn, bytes1(0x11)));
        } else if (probeWord == s) {
            result = keccak256(abi.encodePacked(probeWord, sn, bytes1(0x22)));
        } else {
            // joinedSigil = primarySigil XOR secondarySigil
            result = keccak256(abi.encodePacked(probeWord, sn, bytes1(0x33)));
        }
        assembly { mstore(0, result) return(0, 32) }
    }
}

/// @notice Reservation runtime: ADDRESS-based keccak responder (no opcode restriction)
/// probe(primaryProbe)   → keccak256(probeWord, surveyNote, address(this), 0x11)
/// probe(secondaryProbe) → keccak256(probeWord, surveyNote, address(this), 0x22)
/// probe(joinedProbe)    → keccak256(probeWord, surveyNote, address(this), 0x33)
contract ReservationRuntime {
    bytes32 private immutable _surveyNote;
    bytes32 private immutable _primaryProbe;
    bytes32 private immutable _secondaryProbe;

    constructor(bytes32 surveyNote_, bytes32 primaryProbe_, bytes32 secondaryProbe_) {
        _surveyNote    = surveyNote_;
        _primaryProbe  = primaryProbe_;
        _secondaryProbe = secondaryProbe_;
    }

    fallback() external {
        bytes32 probeWord;
        assembly { probeWord := calldataload(0) }
        address self = address(this);
        bytes32 sn = _surveyNote;
        bytes32 p  = _primaryProbe;
        bytes32 s  = _secondaryProbe;
        bytes32 result;
        if (probeWord == p) {
            result = keccak256(abi.encodePacked(probeWord, sn, self, bytes1(0x11)));
        } else if (probeWord == s) {
            result = keccak256(abi.encodePacked(probeWord, sn, self, bytes1(0x22)));
        } else {
            // joinedProbe = primaryProbe XOR secondaryProbe
            result = keccak256(abi.encodePacked(probeWord, sn, self, bytes1(0x33)));
        }
        assembly { mstore(0, result) return(0, 32) }
    }
}

// ── Operator contract ────────────────────────────────────────────────────────

/// @notice Routes all 22 steps (surveys → staging → deployment → observation → finalization)
///         Called by learner EOA so that tx.origin == learner throughout.
contract OperatorContract {
    IChallenge   private _challenge;
    IEnvelope    private _env;
    IProgram     private _prog;
    IReservation private _res;

    constructor(address challengeAddr) {
        _challenge = IChallenge(challengeAddr);
    }

    function _computeCreate2Address(address deployer, bytes32 salt, bytes32 initCodeHash)
        private pure returns (address)
    {
        return address(uint160(uint256(
            keccak256(abi.encodePacked(bytes1(0xff), deployer, salt, initCodeHash))
        )));
    }

    /// @dev 45-byte XOR responder: CALLDATALOAD(0) XOR surveyNote_prog
    function _buildProgramRuntime(bytes32 surveyNote_prog) private pure returns (bytes memory) {
        return abi.encodePacked(
            hex"6000",       // PUSH1 0x00
            hex"35",         // CALLDATALOAD  → [probeWord]
            hex"7f",         // PUSH32
            surveyNote_prog, // 32 bytes
            hex"18",         // XOR           → [probeWord XOR surveyNote]
            hex"6000",       // PUSH1 0x00
            hex"52",         // MSTORE
            hex"6020",       // PUSH1 0x20
            hex"6000",       // PUSH1 0x00
            hex"f3"          // RETURN
        );
    }

    function runAll() external {
        address learner = tx.origin;
        address op      = address(this);

        // Read module addresses (set during register → _init → factory.deploy)
        _env  = IEnvelope(_challenge.envelopeByLearner(learner));
        _prog = IProgram(_challenge.programByLearner(learner));
        _res  = IReservation(_challenge.reservationByLearner(learner));

        bytes32 seed    = _challenge.seedByLearner(learner);
        address envAddr  = address(_env);
        address progAddr = address(_prog);
        address resAddr  = address(_res);

        // ── Phase 2: Surveys (binds operator on each module) ─────────────────
        // Step 3: surveyArtifact  → binds operator on CinderEnvelope
        bytes32 surveyNote_env  = _env.surveyArtifact(bytes32(0));
        // Step 4: surveyProgram   → binds operator on CinderProgram
        bytes32 surveyNote_prog = _prog.surveyProgram(bytes32(0));
        // Step 5: surveyManifest  → binds operator on CinderReservation
        bytes32 surveyNote_res  = _res.surveyManifest(bytes32(0));

        // ── Build probe contract bytecodes ────────────────────────────────────

        // Program runtime: 45-byte XOR responder (whitelisted opcodes only, ≤96 bytes)
        bytes memory progRuntime     = _buildProgramRuntime(surveyNote_prog);
        bytes32      progRuntimeHash = keccak256(progRuntime);

        // Envelope artifact: keccak responder Solidity contract
        bytes32 primarySigil   = _env.primarySigil();
        bytes32 secondarySigil = _env.secondarySigil();
        bytes memory envArtifactCode = abi.encodePacked(
            type(EnvelopeArtifact).creationCode,
            abi.encode(surveyNote_env, primarySigil, secondarySigil)
        );
        bytes32 envCreationHash = keccak256(envArtifactCode);

        // Reservation runtime: ADDRESS-based keccak responder (no opcode restriction)
        bytes32 primaryProbe   = _res.primaryProbe();
        bytes32 secondaryProbe = _res.secondaryProbe();
        bytes memory resCreationCode = abi.encodePacked(
            type(ReservationRuntime).creationCode,
            abi.encode(surveyNote_res, primaryProbe, secondaryProbe)
        );
        bytes32 resInitHash = keccak256(resCreationCode);
        bytes32 resSalt     = keccak256(abi.encodePacked(seed, "EXPLOIT_SALT_V1"));
        address predictedRes = _computeCreate2Address(resAddr, resSalt, resInitHash);

        // ── Phase 3: Staging ──────────────────────────────────────────────────

        // Step 6: stageRuntime (prereq: res.surveyNote != 0)
        // NOTE: ticket for CinderProgram uses address(program) as first field, not seed
        {
            bytes32 memo   = keccak256(abi.encodePacked(
                surveyNote_prog, surveyNote_res, progRuntimeHash, op, "CINDER_PROG_STAGE"));
            bytes32 ticket = keccak256(abi.encodePacked(
                progAddr, learner, op, surveyNote_prog, progRuntimeHash, memo, uint256(1), "CINDER_PROG_STAGE"));
            _prog.stageRuntime(progRuntimeHash, memo, ticket);
        }

        // Step 7: stageReservation (prereq: env.surveyNote != 0)
        {
            bytes32 memo   = keccak256(abi.encodePacked(
                surveyNote_res, surveyNote_env, resSalt, predictedRes, resInitHash, op, "CINDER_RES_STAGE"));
            bytes32 ticket = keccak256(abi.encodePacked(
                seed, learner, op, surveyNote_res, resSalt, predictedRes, resInitHash, memo, uint256(1), "CINDER_RES_STAGE"));
            _res.stageReservation(resSalt, predictedRes, resInitHash, memo, ticket);
        }

        // Step 8: stageCreation (prereq: prog.surveyNote != 0)
        {
            bytes32 memo   = keccak256(abi.encodePacked(
                surveyNote_env, surveyNote_prog, envCreationHash, op, "CINDER_ENV_STAGE"));
            bytes32 ticket = keccak256(abi.encodePacked(
                seed, learner, op, surveyNote_env, envCreationHash, memo, uint256(1), "CINDER_ENV_STAGE"));
            _env.stageCreation(envCreationHash, memo, ticket);
        }

        // ── Phase 4: Deployment ───────────────────────────────────────────────

        // Step 9: deployRuntime (nonce_prog=1 → 2)
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _prog.stateAnchor(), progRuntimeHash, op, progAddr, "CINDER_PROG_DEPLOY"));
            _prog.deployRuntime(progRuntime, receipt);
        }

        // Step 10: confirmPrediction (nonce_res=1 → 2)
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _res.stateAnchor(), resSalt, predictedRes, op, "CINDER_RES_PREDICT"));
            _res.confirmPrediction(receipt);
        }

        // Step 11: deployReserved (nonce_res=2 → 3)
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _res.predictionAnchor(), resInitHash, op, resAddr, "CINDER_RES_DEPLOY"));
            _res.deployReserved(resCreationCode, receipt);
        }

        // Step 12: deployArtifact (nonce_env=1 → 2)
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _env.stateAnchor(), envCreationHash, op, envAddr, "CINDER_ENV_DEPLOY"));
            _env.deployArtifact(envArtifactCode, receipt);
        }

        // ── Phase 5: Observation / Review ─────────────────────────────────────

        address deployedRtProg = _prog.deployedRuntime();
        address deployedArtEnv = _env.deployedArtifact();
        bytes32 artifactCH     = _env.artifactCodehash();

        // Step 13: openObservation (prereq: env.deployedArtifact != 0; nonce_prog=2 → 3)
        {
            bytes32 runtimeCH = _prog.runtimeCodehash();
            bytes32 memo   = keccak256(abi.encodePacked(
                surveyNote_prog, runtimeCH, deployedArtEnv, "CINDER_PROG_OBSERVE"));
            bytes32 ticket = keccak256(abi.encodePacked(
                progAddr, learner, op, deployedRtProg, memo, uint256(3), "CINDER_PROG_OBSERVE"));
            _prog.openObservation(memo, ticket);
        }

        // Step 14: armReview (prereq: res.predictionAnchor != 0; nonce_env=2 → 3)
        {
            bytes32 predAnchor = _res.predictionAnchor();
            bytes32 memo   = keccak256(abi.encodePacked(
                surveyNote_env, deployedArtEnv, artifactCH, predAnchor, "CINDER_ENV_REVIEW"));
            bytes32 ticket = keccak256(abi.encodePacked(
                seed, learner, op, deployedArtEnv, surveyNote_env, memo, uint256(3), "CINDER_ENV_REVIEW"));
            _env.armReview(memo, ticket);
        }

        // Step 15: captureMirror (prereq: observeAnchor != 0; nonce_prog=3 → 4)
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _prog.observeAnchor(), _prog.observedMask(), op, progAddr, "CINDER_PROG_MIRROR"));
            _prog.captureMirror(receipt);
        }

        // Step 16: reviewPrimary (prereq: prog.deployedRuntime != 0; nonce_res=3 → 4)
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _res.stateAnchor(), _res.deployedRuntime(), deployedRtProg, op, resAddr, "CINDER_RES_REVIEW_A"));
            _res.reviewPrimary(receipt);
        }

        // Step 17: reviewMirror (nonce_res=4 → 5)
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _res.reviewAnchor(), secondaryProbe, op, resAddr, "CINDER_RES_REVIEW_B"));
            _res.reviewMirror(receipt);
        }

        // Step 18: samplePrimary (prereq: reviewAnchor_env != 0; nonce_env=3 → 4)
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _env.reviewAnchor(), primarySigil, op, envAddr, "CINDER_ENV_PRIMARY"));
            _env.samplePrimary(receipt);
        }

        // Step 19: sampleMirror (nonce_env=4 → 5)
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _env.reviewAnchor(), secondarySigil, op, envAddr, "CINDER_ENV_MIRROR"));
            _env.sampleMirror(receipt);
        }

        // ── Phase 6: Finalization ─────────────────────────────────────────────

        // Step 20: finalizeProgram
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _prog.observeAnchor(), _env.reviewAnchor(), _res.predictionAnchor(),
                op, progAddr, "CINDER_PROG_FINAL"));
            _prog.finalizeProgram(receipt);
        }

        // Step 21: finalizeReservation
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _res.reviewAnchor(), _env.reviewAnchor(), _prog.observeAnchor(),
                op, resAddr, "CINDER_RES_FINAL"));
            _res.finalizeReservation(receipt);
        }

        // Step 22: consolidateEnvelope
        {
            bytes32 receipt = keccak256(abi.encodePacked(
                _env.reviewAnchor(), _prog.observeAnchor(), _res.reviewAnchor(),
                op, envAddr, "CINDER_ENV_JOIN"));
            _env.consolidateEnvelope(receipt);
        }
    }
}

// ── Test ─────────────────────────────────────────────────────────────────────

contract SolveTest is Test {
    IChallenge challenge;
    address    learner;
    address    challengeAddr;

    function setUp() public {
        vm.createSelectFork(vm.envString("RPC_URL"));
        challengeAddr = vm.envAddress("CONTRACT_ADDRESS");
        challenge     = IChallenge(challengeAddr);
        learner       = vm.envAddress("USER_ADDRESS");
    }

    function testExploit() public {
        // ── Step 1: Register ──────────────────────────────────────────────────
        // challenger = tx.origin = learner; modules deployed via factory
        vm.prank(learner, learner);
        challenge.register();

        // ── Step 2: Deploy operator contract ──────────────────────────────────
        vm.prank(learner, learner);
        OperatorContract op = new OperatorContract(challengeAddr);

        // ── Step 3: Execute full 22-step solve path ───────────────────────────
        // tx.origin = learner; sub-calls from op have msg.sender = address(op)
        vm.prank(learner, learner);
        op.runAll();

        // ── Step 4: Call solve() to set solvedByLearner[learner] = true ───────
        vm.prank(learner, learner);
        challenge.solve();

        // ── Step 5: Verify ────────────────────────────────────────────────────
        assertTrue(challenge.isSolved(), "challenge not solved");
    }
}
