// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseChallenge} from "./BaseChallenge.sol";
import {WraithFactory} from "./WraithFactory.sol";
import {WraithBundle} from "./WraithBundle.sol";

contract WraithSwitchyard is BaseChallenge {
    string private constant _PROBLEM_NAME = "WraithSwitchyard";
    bytes32 private constant _PROBLEM_HASH = keccak256(abi.encodePacked(_PROBLEM_NAME));

    WraithFactory internal immutable factory;

    mapping(address => address) public bundleByLearner;
    mapping(address => address) public kernelByLearner;
    mapping(address => address) public surveyByLearner;
    mapping(address => address) public logicByLearner;
    mapping(address => address) public proxyByLearner;
    mapping(address => address) public gateByLearner;
    mapping(address => uint256) public targetValueByLearner;

    constructor() {
        factory = new WraithFactory();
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

    function components()
        external
        view
        returns (address kernel, address survey, address logic, address proxy, address gate)
    {
        return _components(tx.origin);
    }

    function _init(address learner, bytes32 seed) internal override {
        uint256 targetValue = (uint256(seed) % 1_000_000) + 1;
        (address kernel, address survey, address logic, address proxy, address gate, address bundle) =
            factory.deploy(learner, seed, targetValue);

        bundleByLearner[learner] = bundle;
        kernelByLearner[learner] = kernel;
        surveyByLearner[learner] = survey;
        logicByLearner[learner] = logic;
        proxyByLearner[learner] = proxy;
        gateByLearner[learner] = gate;
        targetValueByLearner[learner] = targetValue;
    }

    function _verify(address learner, bytes32) internal view override returns (bool) {
        address bundle = bundleByLearner[learner];
        if (bundle == address(0)) return false;
        if (!_hasComponents(learner)) return false;
        return WraithBundle(bundle).routeAnchor(learner) != bytes32(0);
    }

    function _hasComponents(address learner) internal view returns (bool) {
        (address kernelAddr, address surveyAddr, address logicAddr, address proxyAddr, address gateAddr) = _components(learner);
        if (kernelAddr == address(0)) return false;
        if (surveyAddr == address(0)) return false;
        if (logicAddr == address(0)) return false;
        if (proxyAddr == address(0)) return false;
        return gateAddr != address(0);
    }

    function _components(address learner)
        internal
        view
        returns (address kernel, address survey, address logic, address proxy, address gate)
    {
        kernel = kernelByLearner[learner];
        survey = surveyByLearner[learner];
        logic = logicByLearner[learner];
        proxy = proxyByLearner[learner];
        gate = gateByLearner[learner];
    }
}
