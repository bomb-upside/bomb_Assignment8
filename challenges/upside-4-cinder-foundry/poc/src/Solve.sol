// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface ICinderChallenge {
    function register() external;
    function solve() external returns (address learner, bool solved, bytes32 hash);
    function isSolved() external view returns (bool);
    function isRegistered(address learner) external view returns (bool);
    function isInitialized(address learner) external view returns (bool);
    function initializeLearner() external returns (address learner, bytes32 seed);
    function envelopeByLearner(address learner) external view returns (address);
    function programByLearner(address learner) external view returns (address);
    function reservationByLearner(address learner) external view returns (address);
}

interface ICinderEnvelope {
    function seed() external view returns (bytes32);
    function nonce() external view returns (uint256);
    function surveyNote() external view returns (bytes32);
    function stateAnchor() external view returns (bytes32);
    function deployedArtifact() external view returns (address);
    function artifactCodehash() external view returns (bytes32);
    function reviewAnchor() external view returns (bytes32);
    function primarySigil() external view returns (bytes32);
    function secondarySigil() external view returns (bytes32);

    function surveyArtifact(bytes32 binder) external returns (bytes32);
    function stageCreation(bytes32 creationHash, bytes32 memo, bytes32 ticket) external;
    function deployArtifact(bytes memory creationCode, bytes32 receipt) external returns (address deployed);
    function armReview(bytes32 memo, bytes32 ticket) external;
    function samplePrimary(bytes32 receipt) external;
    function sampleMirror(bytes32 receipt) external;
    function consolidateEnvelope(bytes32 receipt) external;
}

interface ICinderProgram {
    function anchorA() external view returns (bytes32);
    function anchorB() external view returns (bytes32);
    function nonce() external view returns (uint256);
    function surveyNote() external view returns (bytes32);
    function stateAnchor() external view returns (bytes32);
    function deployedRuntime() external view returns (address);
    function runtimeCodehash() external view returns (bytes32);
    function observeAnchor() external view returns (bytes32);
    function observedMask() external view returns (bytes32);

    function surveyProgram(bytes32 binder) external returns (bytes32);
    function stageRuntime(bytes32 runtimeHash, bytes32 memo, bytes32 ticket) external;
    function deployRuntime(bytes memory runtimeCode, bytes32 receipt) external returns (address deployed);
    function openObservation(bytes32 memo, bytes32 ticket) external;
    function captureMirror(bytes32 receipt) external;
    function finalizeProgram(bytes32 receipt) external;
}

interface ICinderReservation {
    function seed() external view returns (bytes32);
    function primaryProbe() external view returns (bytes32);
    function secondaryProbe() external view returns (bytes32);
    function nonce() external view returns (uint256);
    function surveyNote() external view returns (bytes32);
    function stateAnchor() external view returns (bytes32);
    function stagedSalt() external view returns (bytes32);
    function predictionAnchor() external view returns (bytes32);
    function deployedRuntime() external view returns (address);
    function reviewAnchor() external view returns (bytes32);

    function surveyManifest(bytes32 binder) external returns (bytes32);
    function stageReservation(bytes32 userSalt, address predictedAddress, bytes32 initHash, bytes32 memo, bytes32 ticket)
        external;
    function confirmPrediction(bytes32 receipt) external;
    function deployReserved(bytes memory creationCode, bytes32 receipt) external returns (address deployed);
    function reviewPrimary(bytes32 receipt) external;
    function reviewMirror(bytes32 receipt) external;
    function finalizeReservation(bytes32 receipt) external;
}

contract EnvelopeArtifact {
    bytes32 internal immutable survey;
    bytes32 internal immutable primary;
    bytes32 internal immutable secondary;
    bytes32 internal immutable joined;

    constructor(bytes32 survey_, bytes32 primary_, bytes32 secondary_) {
        survey = survey_;
        primary = primary_;
        secondary = secondary_;
        joined = bytes32(uint256(primary_) ^ uint256(secondary_));
    }

    fallback() external {
        bytes32 word;
        assembly {
            word := calldataload(0)
        }

        bytes32 out;
        if (word == primary) {
            out = keccak256(abi.encodePacked(word, survey, bytes1(0x11)));
        } else if (word == secondary) {
            out = keccak256(abi.encodePacked(word, survey, bytes1(0x22)));
        } else if (word == joined) {
            out = keccak256(abi.encodePacked(word, survey, bytes1(0x33)));
        } else {
            out = bytes32(uint256(0xDEAD));
        }

        assembly {
            mstore(0x00, out)
            return(0x00, 0x20)
        }
    }
}

contract ReservedRuntime {
    bytes32 internal immutable survey;
    bytes32 internal immutable primary;
    bytes32 internal immutable secondary;
    bytes32 internal immutable joined;

    constructor(bytes32 survey_, bytes32 primary_, bytes32 secondary_) {
        survey = survey_;
        primary = primary_;
        secondary = secondary_;
        joined = bytes32(uint256(primary_) ^ uint256(secondary_));
    }

    fallback() external {
        bytes32 word;
        assembly {
            word := calldataload(0)
        }

        bytes32 out;
        if (word == primary) {
            out = keccak256(abi.encodePacked(word, survey, address(this), bytes1(0x11)));
        } else if (word == secondary) {
            out = keccak256(abi.encodePacked(word, survey, address(this), bytes1(0x22)));
        } else if (word == joined) {
            out = keccak256(abi.encodePacked(word, survey, address(this), bytes1(0x33)));
        } else {
            out = bytes32(uint256(0xBEEF));
        }

        assembly {
            mstore(0x00, out)
            return(0x00, 0x20)
        }
    }
}

contract SolveExploit {
    ICinderChallenge public immutable challenge;

    constructor(address challenge_) {
        challenge = ICinderChallenge(challenge_);
    }

    function execute() external {
        address learner = tx.origin;

        if (!challenge.isRegistered(learner)) {
            challenge.register();
        }
        if (!challenge.isInitialized(learner)) {
            challenge.initializeLearner();
        }

        ICinderEnvelope envelope = ICinderEnvelope(challenge.envelopeByLearner(learner));
        ICinderProgram program = ICinderProgram(challenge.programByLearner(learner));
        ICinderReservation reservation = ICinderReservation(challenge.reservationByLearner(learner));

        // 1) Survey all modules so cross-module stage preconditions become available.
        envelope.surveyArtifact(keccak256("ENV_BINDER"));
        program.surveyProgram(keccak256("PROG_BINDER"));
        reservation.surveyManifest(keccak256("RES_BINDER"));

        // 2) Reservation path (CREATE2 predicted deploy) first.
        bytes32 resSurvey = reservation.surveyNote();
        bytes memory reservationCreation = abi.encodePacked(
            type(ReservedRuntime).creationCode,
            abi.encode(resSurvey, reservation.primaryProbe(), reservation.secondaryProbe())
        );
        bytes32 reservationInitHash = keccak256(reservationCreation);
        bytes32 userSalt = keccak256(abi.encodePacked("RES_SALT", learner));
        address predicted = _computeCreate2Address(address(reservation), userSalt, reservationInitHash);

        bytes32 resMemo = keccak256(
            abi.encodePacked(
                resSurvey,
                envelope.surveyNote(),
                userSalt,
                predicted,
                reservationInitHash,
                address(this),
                "CINDER_RES_STAGE"
            )
        );
        uint256 resNextNonce = reservation.nonce() + 1;
        bytes32 resTicket = keccak256(
            abi.encodePacked(
                reservation.seed(),
                learner,
                address(this),
                resSurvey,
                userSalt,
                predicted,
                reservationInitHash,
                resMemo,
                resNextNonce,
                "CINDER_RES_STAGE"
            )
        );
        reservation.stageReservation(userSalt, predicted, reservationInitHash, resMemo, resTicket);

        bytes32 resPredictReceipt =
            keccak256(abi.encodePacked(reservation.stateAnchor(), userSalt, predicted, address(this), "CINDER_RES_PREDICT"));
        reservation.confirmPrediction(resPredictReceipt);

        bytes32 resDeployReceipt = keccak256(
            abi.encodePacked(
                reservation.predictionAnchor(), reservationInitHash, address(this), address(reservation), "CINDER_RES_DEPLOY"
            )
        );
        reservation.deployReserved(reservationCreation, resDeployReceipt);

        // 3) Program path with handcrafted whitelisted runtime.
        bytes32 progSurvey = program.surveyNote();
        bytes memory runtimeCode = _buildProgramRuntime(progSurvey);
        bytes32 runtimeHash = keccak256(runtimeCode);
        bytes32 progMemo = keccak256(
            abi.encodePacked(
                progSurvey, reservation.surveyNote(), runtimeHash, address(this), "CINDER_PROG_STAGE"
            )
        );
        uint256 progNextNonce = program.nonce() + 1;
        bytes32 progTicket = keccak256(
            abi.encodePacked(
                address(program),
                learner,
                address(this),
                progSurvey,
                runtimeHash,
                progMemo,
                progNextNonce,
                "CINDER_PROG_STAGE"
            )
        );
        program.stageRuntime(runtimeHash, progMemo, progTicket);

        bytes32 progDeployReceipt = keccak256(
            abi.encodePacked(program.stateAnchor(), runtimeHash, address(this), address(program), "CINDER_PROG_DEPLOY")
        );
        program.deployRuntime(runtimeCode, progDeployReceipt);

        // 4) Envelope path with probe-aware artifact.
        bytes32 envSurvey = envelope.surveyNote();
        bytes memory artifactCreation = abi.encodePacked(
            type(EnvelopeArtifact).creationCode,
            abi.encode(envSurvey, envelope.primarySigil(), envelope.secondarySigil())
        );
        bytes32 artifactHash = keccak256(artifactCreation);
        bytes32 envMemo =
            keccak256(abi.encodePacked(envSurvey, program.surveyNote(), artifactHash, address(this), "CINDER_ENV_STAGE"));
        uint256 envNextNonce = envelope.nonce() + 1;
        bytes32 envTicket = keccak256(
            abi.encodePacked(
                envelope.seed(), learner, address(this), envSurvey, artifactHash, envMemo, envNextNonce, "CINDER_ENV_STAGE"
            )
        );
        envelope.stageCreation(artifactHash, envMemo, envTicket);

        bytes32 envDeployReceipt = keccak256(
            abi.encodePacked(envelope.stateAnchor(), artifactHash, address(this), address(envelope), "CINDER_ENV_DEPLOY")
        );
        envelope.deployArtifact(artifactCreation, envDeployReceipt);

        // 5) Cross-module review/observe state transitions.
        bytes32 observeMemo = keccak256(
            abi.encodePacked(
                program.surveyNote(), program.runtimeCodehash(), envelope.deployedArtifact(), "CINDER_PROG_OBSERVE"
            )
        );
        progNextNonce = program.nonce() + 1;
        bytes32 observeTicket = keccak256(
            abi.encodePacked(
                address(program), learner, address(this), program.deployedRuntime(), observeMemo, progNextNonce, "CINDER_PROG_OBSERVE"
            )
        );
        program.openObservation(observeMemo, observeTicket);

        bytes32 resReviewAReceipt = keccak256(
            abi.encodePacked(
                reservation.stateAnchor(),
                reservation.deployedRuntime(),
                program.deployedRuntime(),
                address(this),
                address(reservation),
                "CINDER_RES_REVIEW_A"
            )
        );
        reservation.reviewPrimary(resReviewAReceipt);

        bytes32 armMemo = keccak256(
            abi.encodePacked(
                envelope.surveyNote(),
                envelope.deployedArtifact(),
                envelope.artifactCodehash(),
                reservation.predictionAnchor(),
                "CINDER_ENV_REVIEW"
            )
        );
        envNextNonce = envelope.nonce() + 1;
        bytes32 armTicket = keccak256(
            abi.encodePacked(
                envelope.seed(),
                learner,
                address(this),
                envelope.deployedArtifact(),
                envelope.surveyNote(),
                armMemo,
                envNextNonce,
                "CINDER_ENV_REVIEW"
            )
        );
        envelope.armReview(armMemo, armTicket);

        bytes32 envPrimaryReceipt = keccak256(
            abi.encodePacked(envelope.reviewAnchor(), envelope.primarySigil(), address(this), address(envelope), "CINDER_ENV_PRIMARY")
        );
        envelope.samplePrimary(envPrimaryReceipt);

        bytes32 resReviewBReceipt = keccak256(
            abi.encodePacked(
                reservation.reviewAnchor(), reservation.secondaryProbe(), address(this), address(reservation), "CINDER_RES_REVIEW_B"
            )
        );
        reservation.reviewMirror(resReviewBReceipt);

        bytes32 envMirrorReceipt = keccak256(
            abi.encodePacked(envelope.reviewAnchor(), envelope.secondarySigil(), address(this), address(envelope), "CINDER_ENV_MIRROR")
        );
        envelope.sampleMirror(envMirrorReceipt);

        bytes32 progMirrorReceipt = keccak256(
            abi.encodePacked(program.observeAnchor(), program.observedMask(), address(this), address(program), "CINDER_PROG_MIRROR")
        );
        program.captureMirror(progMirrorReceipt);

        // 6) Finalization.
        bytes32 resFinalReceipt = keccak256(
            abi.encodePacked(
                reservation.reviewAnchor(),
                envelope.reviewAnchor(),
                program.observeAnchor(),
                address(this),
                address(reservation),
                "CINDER_RES_FINAL"
            )
        );
        reservation.finalizeReservation(resFinalReceipt);

        bytes32 envFinalReceipt = keccak256(
            abi.encodePacked(
                envelope.reviewAnchor(),
                program.observeAnchor(),
                reservation.reviewAnchor(),
                address(this),
                address(envelope),
                "CINDER_ENV_JOIN"
            )
        );
        envelope.consolidateEnvelope(envFinalReceipt);

        bytes32 progFinalReceipt = keccak256(
            abi.encodePacked(
                program.observeAnchor(),
                envelope.reviewAnchor(),
                reservation.predictionAnchor(),
                address(this),
                address(program),
                "CINDER_PROG_FINAL"
            )
        );
        program.finalizeProgram(progFinalReceipt);

        challenge.solve();
        require(challenge.isSolved(), "not solved");
    }

    function _computeCreate2Address(address deployer, bytes32 userSalt, bytes32 initCodeHash)
        internal
        pure
        returns (address)
    {
        bytes32 digest = keccak256(abi.encodePacked(bytes1(0xff), deployer, userSalt, initCodeHash));
        return address(uint160(uint256(digest)));
    }

    function _buildProgramRuntime(bytes32 survey) internal pure returns (bytes memory code) {
        code = bytes.concat(
            hex"7f",
            bytes32(survey),
            hex"60003518",
            hex"60005260206000f3"
        );
    }
}
