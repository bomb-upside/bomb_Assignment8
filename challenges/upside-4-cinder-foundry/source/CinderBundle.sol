// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ICinderEnvelope, ICinderProgram, ICinderReservation} from "./CinderInterfaces.sol";

contract CinderBundle {
    address public immutable learner;
    address public immutable envelopeModule;
    address public immutable programModule;
    address public immutable reservationModule;

    constructor(address learner_, address envelope_, address program_, address reservation_) {
        learner = learner_;
        envelopeModule = envelope_;
        programModule = program_;
        reservationModule = reservation_;
    }

    function components() external view returns (address, address, address) {
        return (envelopeModule, programModule, reservationModule);
    }

    function routeAnchor(address expectedOrigin) external view returns (bytes32) {
        address operator = ICinderEnvelope(envelopeModule).operator();
        bytes32 entryAnchor = _entryAnchor(operator);
        if (entryAnchor == bytes32(0)) return bytes32(0);

        bytes32 participantAnchor = _participantAnchor(expectedOrigin, operator);
        if (participantAnchor == bytes32(0)) return bytes32(0);

        bytes32 envelopeAnchor = _envelopeAnchor();
        if (envelopeAnchor == bytes32(0)) return bytes32(0);

        bytes32 programAnchor = _programAnchor();
        if (programAnchor == bytes32(0)) return bytes32(0);

        bytes32 reservationAnchor = _reservationAnchor();
        if (reservationAnchor == bytes32(0)) return bytes32(0);

        bytes32 couplingAnchor = _couplingAnchor();
        if (couplingAnchor == bytes32(0)) return bytes32(0);

        return keccak256(
            abi.encodePacked(
                entryAnchor,
                participantAnchor,
                envelopeAnchor,
                programAnchor,
                reservationAnchor,
                couplingAnchor,
                uint256(0x01)
            )
        );
    }

    function _entryAnchor(address operator) internal view returns (bytes32) {
        if (operator == address(0)) return bytes32(0);
        if (operator.code.length == 0) return bytes32(0);
        return keccak256(abi.encodePacked(operator, uint256(0x11)));
    }

    function _participantAnchor(address expectedOrigin, address operator) internal view returns (bytes32) {
        ICinderEnvelope envelope_ = ICinderEnvelope(envelopeModule);
        ICinderProgram program_ = ICinderProgram(programModule);
        ICinderReservation reservation_ = ICinderReservation(reservationModule);
        if (expectedOrigin != learner) return bytes32(0);
        if (envelope_.learner() != expectedOrigin) return bytes32(0);
        if (program_.learner() != expectedOrigin) return bytes32(0);
        if (reservation_.learner() != expectedOrigin) return bytes32(0);
        if (envelope_.operator() != operator) return bytes32(0);
        if (program_.operator() != operator) return bytes32(0);
        if (reservation_.operator() != operator) return bytes32(0);
        return keccak256(abi.encodePacked(expectedOrigin, operator, uint256(0x21)));
    }

    function _envelopeAnchor() internal view returns (bytes32) {
        ICinderEnvelope envelope_ = ICinderEnvelope(envelopeModule);
        if (envelope_.deployedArtifact() == address(0)) return bytes32(0);
        if (envelope_.deployedArtifact().code.length == 0) return bytes32(0);
        if (envelope_.artifactCodehash() == bytes32(0)) return bytes32(0);
        if (!envelope_.sizedOk()) return bytes32(0);
        if (envelope_.reviewAnchor() == bytes32(0)) return bytes32(0);
        if (envelope_.primaryEcho() == bytes32(0)) return bytes32(0);
        if (envelope_.mirrorEcho() == bytes32(0)) return bytes32(0);
        if (envelope_.joinedEcho() == bytes32(0)) return bytes32(0);
        if (!envelope_.settled()) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                envelope_.surveyNote(),
                envelope_.stateAnchor(),
                envelope_.artifactCodehash(),
                envelope_.reviewAnchor(),
                envelope_.primaryEcho(),
                envelope_.mirrorEcho(),
                envelope_.joinedEcho(),
                uint256(0x31)
            )
        );
    }

    function _programAnchor() internal view returns (bytes32) {
        ICinderProgram program_ = ICinderProgram(programModule);
        if (program_.deployedRuntime() == address(0)) return bytes32(0);
        if (program_.deployedRuntime().code.length == 0) return bytes32(0);
        if (program_.runtimeCodehash() == bytes32(0)) return bytes32(0);
        if (!program_.runtimeWhitelistOk()) return bytes32(0);
        if (program_.observeAnchor() == bytes32(0)) return bytes32(0);
        if (program_.observedMask() == bytes32(0)) return bytes32(0);
        if (program_.observedMask() != program_.surveyNote()) return bytes32(0);
        if (program_.mirrorEcho() == bytes32(0)) return bytes32(0);
        if (program_.joinedEcho() == bytes32(0)) return bytes32(0);
        if (!program_.programProbeOk()) return bytes32(0);
        if (!program_.settled()) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                program_.surveyNote(),
                program_.stateAnchor(),
                program_.runtimeCodehash(),
                program_.observeAnchor(),
                program_.observedMask(),
                program_.mirrorEcho(),
                program_.joinedEcho(),
                program_.anchorA(),
                program_.anchorB(),
                uint256(0x41)
            )
        );
    }

    function _reservationAnchor() internal view returns (bytes32) {
        ICinderReservation reservation_ = ICinderReservation(reservationModule);
        if (reservation_.stagedPredicted() == address(0)) return bytes32(0);
        if (reservation_.predictionAnchor() == bytes32(0)) return bytes32(0);
        if (reservation_.deployedRuntime() == address(0)) return bytes32(0);
        if (reservation_.deployedRuntime().code.length == 0) return bytes32(0);
        if (reservation_.deployedSalt() == bytes32(0)) return bytes32(0);
        if (!reservation_.create2Matched()) return bytes32(0);
        if (reservation_.reviewAnchor() == bytes32(0)) return bytes32(0);
        if (reservation_.mirrorEcho() == bytes32(0)) return bytes32(0);
        if (reservation_.joinedEcho() == bytes32(0)) return bytes32(0);
        if (!reservation_.runtimeCheckOk()) return bytes32(0);
        if (!reservation_.settled()) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                reservation_.surveyNote(),
                reservation_.stateAnchor(),
                reservation_.predictionAnchor(),
                reservation_.reviewAnchor(),
                reservation_.stagedPredicted(),
                reservation_.deployedRuntime(),
                reservation_.deployedSalt(),
                reservation_.mirrorEcho(),
                reservation_.joinedEcho(),
                reservation_.primaryProbe(),
                reservation_.secondaryProbe(),
                uint256(0x51)
            )
        );
    }

    function _couplingAnchor() internal view returns (bytes32) {
        ICinderEnvelope envelope_ = ICinderEnvelope(envelopeModule);
        ICinderProgram program_ = ICinderProgram(programModule);
        ICinderReservation reservation_ = ICinderReservation(reservationModule);

        if (envelope_.programModule() != programModule) return bytes32(0);
        if (envelope_.reservationModule() != reservationModule) return bytes32(0);
        if (program_.envelopeModule() != envelopeModule) return bytes32(0);
        if (program_.reservationModule() != reservationModule) return bytes32(0);
        if (reservation_.envelopeModule() != envelopeModule) return bytes32(0);
        if (reservation_.programModule() != programModule) return bytes32(0);

        if (envelope_.surveyNote() == bytes32(0)) return bytes32(0);
        if (program_.surveyNote() == bytes32(0)) return bytes32(0);
        if (reservation_.surveyNote() == bytes32(0)) return bytes32(0);
        if (envelope_.stateAnchor() == bytes32(0)) return bytes32(0);
        if (program_.stateAnchor() == bytes32(0)) return bytes32(0);
        if (reservation_.stateAnchor() == bytes32(0)) return bytes32(0);

        if (reservation_.stagedPredicted() != reservation_.deployedRuntime()) return bytes32(0);
        if (reservation_.stagedSalt() != reservation_.deployedSalt()) return bytes32(0);
        if (envelope_.deployedArtifact() == program_.deployedRuntime()) return bytes32(0);
        if (program_.deployedRuntime() == reservation_.deployedRuntime()) return bytes32(0);
        if (reservation_.deployedRuntime() == envelope_.deployedArtifact()) return bytes32(0);

        return keccak256(
            abi.encodePacked(
                envelope_.surveyNote(),
                program_.surveyNote(),
                reservation_.surveyNote(),
                envelope_.stateAnchor(),
                program_.stateAnchor(),
                reservation_.stateAnchor(),
                reservation_.stagedPredicted(),
                reservation_.deployedRuntime(),
                reservation_.deployedSalt(),
                uint256(0x61)
            )
        );
    }
}
