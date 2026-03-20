// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseChallenge} from "./BaseChallenge.sol";
import {DirgeFactory} from "./DirgeFactory.sol";
import {DirgeBundle} from "./DirgeBundle.sol";

contract DirgeSemantics is BaseChallenge {
    string private constant _PROBLEM_NAME = "DirgeSemantics";
    bytes32 private constant _PROBLEM_HASH = keccak256(abi.encodePacked(_PROBLEM_NAME));

    DirgeFactory internal immutable factory;

    mapping(address => address) public reliquaryByLearner;
    mapping(address => address) public emberByLearner;
    mapping(address => address) public chorusByLearner;
    mapping(address => address) public oracleByLearner;

    constructor() {
        factory = new DirgeFactory();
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
        (address arithmetic, address revertModule, address probe, address bundle) = factory.deploy(learner, seed);
        emberByLearner[learner] = arithmetic;
        chorusByLearner[learner] = revertModule;
        oracleByLearner[learner] = probe;
        reliquaryByLearner[learner] = bundle;
    }

    function _verify(address learner, bytes32) internal view override returns (bool) {
        address bundle = reliquaryByLearner[learner];
        if (bundle == address(0)) return false;
        if (!_hasComponents(learner)) return false;
        return DirgeBundle(bundle).routeAnchor(learner) != bytes32(0);
    }

    function _hasComponents(address learner) internal view returns (bool) {
        if (emberByLearner[learner] == address(0)) return false;
        if (chorusByLearner[learner] == address(0)) return false;
        return oracleByLearner[learner] != address(0);
    }
}
