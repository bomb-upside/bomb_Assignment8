// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/Solve.sol";

contract Solve is Script {
    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address challengeAddr = vm.envAddress("CONTRACT_ADDRESS");
        address learner = vm.addr(pk);

        vm.startBroadcast(pk);

        IChallengeLike challenge = IChallengeLike(challengeAddr);

        challenge.register();

        AfterimageExploitUsher usher = new AfterimageExploitUsher();
        usher.execute(challengeAddr, learner);

        challenge.solve();

        vm.stopBroadcast();

        require(challenge.isSolved(), "Exploit failed: isSolved is false");
    }
}
