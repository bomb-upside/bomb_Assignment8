// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import {DirgeExploit, IChallenge} from "../src/Solve.sol";

contract Solve is Script {
    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address challengeAddr = vm.envAddress("CONTRACT_ADDRESS");
        address user = vm.addr(pk);

        vm.startBroadcast(pk);

        DirgeExploit exploit = new DirgeExploit(challengeAddr, user);
        exploit.execute();

        vm.stopBroadcast();

        require(IChallenge(challengeAddr).isSolved(), "challenge not solved");
    }
}
