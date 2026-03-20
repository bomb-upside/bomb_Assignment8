// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import {IChallengeLike, WraithExploit} from "../src/Solve.sol";

contract Solve is Script {
    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        IChallengeLike challenge = IChallengeLike(vm.envAddress("CONTRACT_ADDRESS"));

        vm.startBroadcast(pk);

        WraithExploit exploit = new WraithExploit();
        exploit.execute(challenge);

        vm.stopBroadcast();

        require(challenge.isSolved(), "exploit failed");
    }
}
