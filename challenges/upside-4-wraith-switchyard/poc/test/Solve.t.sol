// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import {IChallengeLike, WraithExploit} from "../src/Solve.sol";

contract SolveTest is Test {
    IChallengeLike internal challenge;
    address internal attacker;

    function setUp() public {
        vm.createSelectFork(vm.envString("RPC_URL"));
        challenge = IChallengeLike(vm.envAddress("CONTRACT_ADDRESS"));
        attacker = vm.addr(vm.envUint("PRIVATE_KEY"));
    }

    function testExploit() public {
        vm.startPrank(attacker, attacker);

        WraithExploit exploit = new WraithExploit();
        exploit.execute(challenge);

        vm.stopPrank();

        assertTrue(challenge.isSolved(), "challenge not solved");
    }
}
