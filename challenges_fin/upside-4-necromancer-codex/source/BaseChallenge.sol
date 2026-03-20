// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IChallenge} from "./IChallenge.sol";

abstract contract BaseChallenge is IChallenge {
    error LearnerNotRegistered(address learner);
    error ChallengeNotInitialized(address learner);

    mapping(address => bool) public registeredByLearner;
    mapping(address => bool) public solvedByLearner;
    mapping(address => bool) public initialized;
    mapping(address => bytes32) public seedByLearner;

    function problemName() public pure virtual override returns (string memory);

    function problemHash() public pure virtual override returns (bytes32) {
        return keccak256(abi.encodePacked(problemName()));
    }

    function registerLearner() external virtual override returns (address learner) {
        learner = tx.origin;
        registeredByLearner[learner] = true;
    }

    function initializeLearner() external virtual override returns (address learner, bytes32 seed) {
        learner = tx.origin;
        if (!registeredByLearner[learner]) revert LearnerNotRegistered(learner);

        if (!initialized[learner]) {
            seed = _generate(learner);
            seedByLearner[learner] = seed;
            initialized[learner] = true;
            _init(learner, seed);
        } else {
            seed = seedByLearner[learner];
        }
    }

    function solve() external virtual override returns (address learner, bool solved, bytes32 hash) {
        learner = tx.origin;
        if (!registeredByLearner[learner]) revert LearnerNotRegistered(learner);
        if (!initialized[learner]) revert ChallengeNotInitialized(learner);

        if (!solvedByLearner[learner] && _verify(learner, seedByLearner[learner])) {
            solvedByLearner[learner] = true;
        }

        solved = solvedByLearner[learner];
        hash = problemHash();
    }

    function isSolved(address learner) external view override returns (bool) {
        return solvedByLearner[learner];
    }

    function isRegistered(address learner) external view override returns (bool) {
        return registeredByLearner[learner];
    }

    function isInitialized(address learner) external view override returns (bool) {
        return initialized[learner];
    }

    function _requireInitialized(address learner) internal view {
        if (!initialized[learner]) revert ChallengeNotInitialized(learner);
    }

    function _generate(address learner) internal view virtual returns (bytes32) {
        return keccak256(abi.encodePacked(block.chainid, address(this), learner, problemName()));
    }

    function _init(address learner, bytes32 seed) internal virtual;

    function _verify(address learner, bytes32 seed) internal view virtual returns (bool);
}
