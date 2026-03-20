// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "forge-std/console2.sol";
import {IChallenge, EnvelopeExploitLogic} from "../src/Solve.sol";

contract Solve is Script, EnvelopeExploitLogic {
    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address attacker = vm.addr(pk);
        IChallenge challenge = IChallenge(vm.envAddress("CONTRACT_ADDRESS"));

        vm.startBroadcast(pk);
        executeExploit(challenge, attacker);
        vm.stopBroadcast();

        bool solved = challenge.isSolved();
        console2.log("isSolved:", solved);
        require(solved, "exploit failed");
    }
}
