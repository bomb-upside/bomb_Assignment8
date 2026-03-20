// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import {SolveExploit} from "../src/Solve.sol";

interface IChallengeView {
    function isSolved() external view returns (bool);
}

contract Solve is Script {
    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address challengeAddress = vm.envAddress("CONTRACT_ADDRESS");

        vm.startBroadcast(pk);

        SolveExploit exploit = new SolveExploit(challengeAddress);
        exploit.execute();

        vm.stopBroadcast();

        require(IChallengeView(challengeAddress).isSolved(), "Exploit failed");
    }
}
