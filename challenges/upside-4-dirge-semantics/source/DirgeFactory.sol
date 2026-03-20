// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {DirgeArithmetic} from "./DirgeArithmetic.sol";
import {DirgeRevert} from "./DirgeRevert.sol";
import {DirgeProbe} from "./DirgeProbe.sol";
import {DirgeBundle} from "./DirgeBundle.sol";

contract DirgeFactory {
    function deploy(address learner, bytes32 seed)
        external
        returns (address arithmetic, address revertModule, address probe, address bundle)
    {
        DirgeArithmetic arithmeticTarget = new DirgeArithmetic();
        arithmeticTarget.initialize(learner, seed);

        DirgeProbe probeTarget = new DirgeProbe();

        DirgeRevert revertTarget = new DirgeRevert();
        revertTarget.initialize(learner, address(arithmeticTarget), address(probeTarget));

        arithmeticTarget.inviteChoir(address(revertTarget));

        DirgeBundle verifyBundle = new DirgeBundle(learner, address(arithmeticTarget), address(revertTarget), address(probeTarget));

        arithmetic = address(arithmeticTarget);
        revertModule = address(revertTarget);
        probe = address(probeTarget);
        bundle = address(verifyBundle);
    }
}
