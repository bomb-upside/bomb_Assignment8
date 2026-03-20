// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {AfterimageReturndata} from "./AfterimageReturndata.sol";
import {AfterimageTransient} from "./AfterimageTransient.sol";
import {AfterimageOracleBounded, AfterimageOracleOversize} from "./AfterimageOracle.sol";
import {AfterimageBundle} from "./AfterimageBundle.sol";

contract AfterimageFactory {
    address public immutable boundedOracle;
    address public immutable oversizeOracle;

    constructor() {
        boundedOracle = address(new AfterimageOracleBounded());
        oversizeOracle = address(new AfterimageOracleOversize());
    }

    function deploy(address learner, bytes32 seed)
        external
        returns (address wakeModule, address shadeModule, address bundle)
    {
        AfterimageReturndata returndataTarget = new AfterimageReturndata();
        returndataTarget.initialize(learner, seed, boundedOracle, oversizeOracle);

        AfterimageTransient transientTarget = new AfterimageTransient(learner, seed);

        returndataTarget.linkShade(address(transientTarget));
        transientTarget.linkWake(address(returndataTarget));

        AfterimageOracleBounded(boundedOracle).bindLab(address(returndataTarget));
        AfterimageOracleOversize(oversizeOracle).bindLab(address(returndataTarget));

        wakeModule = address(returndataTarget);
        shadeModule = address(transientTarget);
        bundle = address(new AfterimageBundle(learner, wakeModule, shadeModule));
    }
}

