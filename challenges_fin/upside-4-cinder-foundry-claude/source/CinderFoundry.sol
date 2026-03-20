// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseChallenge} from "./BaseChallenge.sol";
import {CinderFactory} from "./CinderFactory.sol";
import {CinderBundle} from "./CinderBundle.sol";

contract CinderFoundry is BaseChallenge {
    string private constant _PROBLEM_NAME = "CinderFoundry";
    bytes32 private constant _PROBLEM_HASH = keccak256(abi.encodePacked(_PROBLEM_NAME));

    CinderFactory internal immutable factory;

    mapping(address => address) public envelopeByLearner;
    mapping(address => address) public programByLearner;
    mapping(address => address) public reservationByLearner;
    mapping(address => address) public bundleByLearner;

    constructor() {
        factory = new CinderFactory();
    }

    function problemName() public pure override returns (string memory) {
        return _PROBLEM_NAME;
    }

    function problemHash() public pure override returns (bytes32) {
        return _PROBLEM_HASH;
    }

    function targetAddress() external view returns (address) {
        return address(this);
    }

    function _init(address learner, bytes32 seed) internal override {
        (address envelope, address program, address reservation, address bundle) = factory.deploy(learner, seed);
        envelopeByLearner[learner] = envelope;
        programByLearner[learner] = program;
        reservationByLearner[learner] = reservation;
        bundleByLearner[learner] = bundle;
    }

    function _verify(address learner, bytes32) internal view override returns (bool) {
        address bundle = bundleByLearner[learner];
        if (bundle == address(0)) return false;
        if (!_hasComponents(learner)) return false;
        return CinderBundle(bundle).routeAnchor(learner) != bytes32(0);
    }

    function _hasComponents(address learner) internal view returns (bool) {
        if (envelopeByLearner[learner] == address(0)) return false;
        if (programByLearner[learner] == address(0)) return false;
        return reservationByLearner[learner] != address(0);
    }
}
