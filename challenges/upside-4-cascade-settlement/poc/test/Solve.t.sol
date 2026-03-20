// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import {CascadeExploit, ILevel} from "../src/Solve.sol";

contract SolveTest is Test {
    ILevel internal level;
    CascadeExploit internal exploit;

    uint256 internal userPk;
    address internal user;

    function setUp() public {
        vm.createSelectFork(vm.envString("RPC_URL"));

        userPk = vm.envUint("PRIVATE_KEY");
        user = vm.addr(userPk);
        level = ILevel(vm.envAddress("CONTRACT_ADDRESS"));
        exploit = new CascadeExploit(address(level));
    }

    function testExploit() public {
        uint256 deadline = block.timestamp + 1 days;
        uint256 salt = uint256(keccak256("cascade-salt"));
        bytes32 digest = exploit.permitDigest(deadline, salt);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(userPk, digest);

        vm.startPrank(user, user);
        level.enroll();
        level.setActiveActor(address(exploit));
        exploit.execute(deadline, salt, v, r, s);
        vm.stopPrank();

        assertTrue(level.isSolved(), "challenge not solved");
    }
}
