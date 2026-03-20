// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import {IChallenge, EnvelopeExploitLogic} from "../src/Solve.sol";

contract SolveTest is Test, EnvelopeExploitLogic {
    IChallenge internal challenge;
    uint256 internal attackerPk;
    address internal attacker;

    function setUp() public {
        vm.createSelectFork(vm.envString("RPC_URL"));
        challenge = IChallenge(vm.envAddress("CONTRACT_ADDRESS"));
        attackerPk = vm.envUint("PRIVATE_KEY");
        attacker = vm.addr(attackerPk);
        vm.deal(attacker, 1 ether);
    }

    function testExploit() public {
        vm.startPrank(attacker);
        executeExploit(challenge, attacker);
        vm.stopPrank();

        assertTrue(challenge.isSolved(), "challenge not solved");
    }
}
