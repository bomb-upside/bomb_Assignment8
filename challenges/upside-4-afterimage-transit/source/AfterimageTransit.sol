// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseChallenge} from "./BaseChallenge.sol";
import {AfterimageFactory} from "./AfterimageFactory.sol";
import {AfterimageBundle} from "./AfterimageBundle.sol";

contract AfterimageTransit is BaseChallenge {
    string private constant _PROBLEM_NAME = "AfterimageTransit";
    bytes32 private constant _PROBLEM_HASH = keccak256(abi.encodePacked(_PROBLEM_NAME));

    AfterimageFactory internal immutable factory;

    mapping(address => address) public bundleByLearner;
    mapping(address => address) public returndataByLearner;
    mapping(address => address) public transientByLearner;

    constructor() {
        factory = new AfterimageFactory();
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
        (address wakeModule, address shadeModule, address bundle) = factory.deploy(learner, seed);
        returndataByLearner[learner] = wakeModule;
        transientByLearner[learner] = shadeModule;
        bundleByLearner[learner] = bundle;
    }

    function _verify(address learner, bytes32) internal view override returns (bool) {
        address bundle = bundleByLearner[learner];
        if (bundle == address(0)) return false;
        if (!_hasComponents(learner)) return false;
        return AfterimageBundle(bundle).routeAnchor(learner) != bytes32(0);
    }

    function _hasComponents(address learner) internal view returns (bool) {
        if (returndataByLearner[learner] == address(0)) return false;
        return transientByLearner[learner] != address(0);
    }
}
