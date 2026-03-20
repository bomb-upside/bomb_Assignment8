// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "forge-std/Test.sol";
import "../src/Solve.sol";
import "source/Challenge.sol";

contract SolveTest is Test {
    Challenge challenge;
    address player;

    function setUp() public {
        challenge = new Challenge();
        player = makeAddr("player");
    }

    function testExploit() public {
        // Step 1: register as player (tx.origin = player, msg.sender = player via prank)
        vm.prank(player, player);
        challenge.register();

        // Step 2: get module addresses
        address rdAddr = challenge.returndataByLearner(player);
        address trAddr = challenge.transientByLearner(player);

        // Step 3: deploy solver and exploit (tx.origin = player throughout)
        vm.startPrank(player, player);
        Solve solver = new Solve(address(challenge), rdAddr, trAddr);
        solver.exploit();
        vm.stopPrank();

        // Step 4: verify
        assertTrue(challenge.isSolved(), "challenge not solved");
    }
}
