// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.24;

import "./WraithSwitchyard.sol";

contract Challenge is WraithSwitchyard {
    address private challenger;

    function register() external {
        require(challenger == address(0));
        challenger = tx.origin;

        this.registerLearner();
        this.initializeLearner();
    }

    function isSolved() external view returns (bool) {
        return challenger != address(0) && solvedByLearner[challenger];
    }
}
