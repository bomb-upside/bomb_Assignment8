// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/challenge/Challenge.sol";
import "../src/Solve.sol";

contract SolveTest is Test {
    Challenge internal challenge;
    address internal attacker;

    function setUp() public {
        challenge = new Challenge();
        attacker = makeAddr("attacker");
    }

    function testExploit() public {
        vm.startPrank(attacker, attacker);

        // S-01 TP: seize challenger identity first.
        challenge.register();

        // Use a single usher contract so both modules bind the same operator.
        AfterimageExploitUsher usher = new AfterimageExploitUsher();
        usher.execute(address(challenge), attacker);

        challenge.solve();
        vm.stopPrank();

        assertTrue(challenge.isSolved(), "challenge not solved");
    }
}
