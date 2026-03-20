// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {CinderEnvelope} from "./CinderEnvelope.sol";
import {CinderProgram} from "./CinderProgram.sol";
import {CinderReservation} from "./CinderReservation.sol";
import {CinderBundle} from "./CinderBundle.sol";
import {CinderEnvelopeForge, CinderProgramForge, CinderReservationForge} from "./CinderForgeHelper.sol";

contract CinderFactory {
    address public immutable envelopeForge;
    address public immutable programForge;
    address public immutable reservationForge;

    constructor() {
        envelopeForge = address(new CinderEnvelopeForge());
        programForge = address(new CinderProgramForge());
        reservationForge = address(new CinderReservationForge());
    }

    function deploy(address learner, bytes32 seed)
        external
        returns (address envelope, address program, address reservation, address bundle)
    {
        CinderEnvelope envelopeTarget = CinderEnvelope(CinderEnvelopeForge(envelopeForge).create(learner, seed));
        CinderProgram programTarget = CinderProgram(CinderProgramForge(programForge).create(learner, seed));
        CinderReservation reservationTarget =
            CinderReservation(CinderReservationForge(reservationForge).create(learner, seed));

        envelopeTarget.bindPeers(address(programTarget), address(reservationTarget));
        programTarget.bindPeers(address(envelopeTarget), address(reservationTarget));
        reservationTarget.bindPeers(address(envelopeTarget), address(programTarget));

        CinderBundle bundleTarget =
            new CinderBundle(learner, address(envelopeTarget), address(programTarget), address(reservationTarget));

        envelope = address(envelopeTarget);
        program = address(programTarget);
        reservation = address(reservationTarget);
        bundle = address(bundleTarget);
    }
}
