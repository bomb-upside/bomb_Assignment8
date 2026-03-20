// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import {DirgeExploit, IChallenge} from "../src/Solve.sol";

contract SolveTest is Test {
    IChallenge internal challenge;
    DirgeExploit internal exploit;

    uint256 internal userPk;
    address internal user;

    function setUp() public {
        vm.createSelectFork(vm.envString("RPC_URL"));

        userPk = vm.envUint("PRIVATE_KEY");
        user = vm.addr(userPk);
        challenge = IChallenge(vm.envAddress("CONTRACT_ADDRESS"));
        exploit = new DirgeExploit(address(challenge), user);
    }

    function testExploit() public {
        vm.startPrank(user, user);
        exploit.execute();
        vm.stopPrank();

        assertTrue(challenge.isSolved(), "challenge not solved");
    }
}
