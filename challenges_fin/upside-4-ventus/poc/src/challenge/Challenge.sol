// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.24;

import "./VentusProgramArena.sol";

contract Challenge is VentusProgramArena {
    address public challenger;
    bool public challengeRegistered;

    event Register(address indexed challenger, bool indexed registered);

    modifier notRegisteredYet() {
        require(!challengeRegistered, "Challenge already initialized");
        _;
    }

    constructor() payable {}

    function register() external notRegisteredYet returns (bool) {
        challengeRegistered = true;
        challenger = tx.origin;

        this.registerLearner();
        this.initializeLearner();

        emit Register(challenger, challengeRegistered);
        return true;
    }

    function isSolved() external view returns (bool) {
        require(challenger != address(0), "Challenge not registered");
        return solvedByLearner[challenger];
    }
}
