// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import {Challenge} from "../src/challenge/Challenge.sol";
import {SolveExploit} from "../src/Solve.sol";

contract SolveTest is Test {
    Challenge internal challenge;
    address internal attacker;

    function setUp() public {
        challenge = new Challenge();
        attacker = makeAddr("attacker");
    }

    function testExploit() public {
        vm.startPrank(attacker);

        SolveExploit exploit = new SolveExploit(address(challenge));
        exploit.execute();

        vm.stopPrank();
        assertTrue(challenge.isSolved(), "challenge not solved");
    }
}
