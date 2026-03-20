// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {WraithKernel} from "./WraithKernel.sol";
import {WraithSurvey} from "./WraithSurvey.sol";
import {WraithContextLogic, WraithContextProxy} from "./WraithContext.sol";
import {WraithGate} from "./WraithGate.sol";
import {WraithBundle} from "./WraithBundle.sol";
import {WraithClones} from "./WraithClones.sol";

contract WraithFactory {
    address public immutable kernelImplementation;
    address public immutable surveyImplementation;
    address public immutable logicImplementation;
    address public immutable proxyImplementation;
    address public immutable gateImplementation;

    constructor() {
        kernelImplementation = address(new WraithKernel());
        surveyImplementation = address(new WraithSurvey());
        logicImplementation = address(new WraithContextLogic());
        proxyImplementation = address(new WraithContextProxy());
        gateImplementation = address(new WraithGate());
    }

    function deploy(address learner, bytes32 seed, uint256 targetValue)
        external
        returns (address kernel, address survey, address logic, address proxy, address gate, address bundle)
    {
        kernel = WraithClones.clone(kernelImplementation);
        WraithKernel(kernel).initialize(learner, seed);

        survey = WraithClones.clone(surveyImplementation);
        WraithSurvey(survey).initialize(learner, seed, kernel);

        logic = WraithClones.clone(logicImplementation);
        WraithContextLogic(logic).initialize(learner, kernel, survey, targetValue);

        proxy = WraithClones.clone(proxyImplementation);
        WraithContextProxy(proxy).initialize(logic, learner, kernel, survey, targetValue);

        gate = WraithClones.clone(gateImplementation);
        WraithGate(gate).initialize(learner, seed, survey, proxy);

        WraithKernel(kernel).bindModules(survey, logic, proxy, gate);

        bundle = address(new WraithBundle(learner, targetValue, kernel, survey, logic, proxy, gate));
    }
}
