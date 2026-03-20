// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {CinderEnvelope} from "./CinderEnvelope.sol";
import {CinderProgram} from "./CinderProgram.sol";
import {CinderReservation} from "./CinderReservation.sol";

contract CinderEnvelopeForge {
    function create(address learner, bytes32 seed) external returns (address) {
        return address(new CinderEnvelope(learner, seed));
    }
}

contract CinderProgramForge {
    function create(address learner, bytes32 seed) external returns (address) {
        return address(new CinderProgram(learner, seed));
    }
}

contract CinderReservationForge {
    function create(address learner, bytes32 seed) external returns (address) {
        return address(new CinderReservation(learner, seed));
    }
}
