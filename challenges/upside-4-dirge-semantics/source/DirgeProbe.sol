// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

contract DirgeProbe {
    error ExpectedCustom(uint256 code);

    function triggerPanic(uint256 value) external pure returns (uint256) {
        return value + 1;
    }

    function triggerCustom() external pure {
        revert ExpectedCustom(1);
    }
}
