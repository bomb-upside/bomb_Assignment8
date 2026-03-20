// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IChallenge {
    function registerLearner() external returns (address learner);

    function initializeLearner() external returns (address learner, bytes32 seed);

    function solve() external returns (address learner, bool solved, bytes32 problemHash);

    function isRegistered(address learner) external view returns (bool);

    function isInitialized(address learner) external view returns (bool);

    function isSolved(address learner) external view returns (bool);

    function problemName() external pure returns (string memory);

    function problemHash() external pure returns (bytes32);
}
