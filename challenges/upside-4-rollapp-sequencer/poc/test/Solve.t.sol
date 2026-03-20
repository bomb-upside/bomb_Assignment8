// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import {IChallenge, RollappExploit} from "../src/Solve.sol";

contract SolveTest is Test {
    IChallenge internal challenge;
    address internal player;

    function setUp() public {
        vm.createSelectFork(vm.envString("RPC_URL"));
        challenge = IChallenge(vm.envAddress("CONTRACT_ADDRESS"));
        player = vm.envAddress("USER_ADDRESS");
    }

    function testExploit() public {
        vm.startPrank(player, player);

        if (challenge.isSolved()) {
            vm.stopPrank();
            assertTrue(true);
            return;
        }

        if (challenge.challenger() == address(0)) {
            challenge.register();
        }

        RollappExploit exploit = new RollappExploit();
        exploit.bindManifestAndWindow(address(challenge), player, true);
        for (uint256 i = 0; i < 5; ++i) {
            exploit.executeState(address(challenge), player, i, true);
        }
        bool solved = challenge.isSolved();

        vm.stopPrank();

        assertTrue(solved, "challenge not solved");
        assertTrue(challenge.isSolved(), "challenge not solved");
    }
}
