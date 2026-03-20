// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

library NecromancerClones {
    function clone(address implementation) internal returns (address instance) {
        assembly {
            mstore(
                0x00,
                or(
                    shr(232, shl(96, implementation)),
                    0x3d602d80600a3d3981f3363d3d373d3d3d363d73000000
                )
            )
            mstore(
                0x20,
                or(shl(120, implementation), 0x5af43d82803e903d91602b57fd5bf3)
            )
            instance := create(0, 0x09, 0x37)
        }
        require(instance != address(0), "ERR");
    }
}
