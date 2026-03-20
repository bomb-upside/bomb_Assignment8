// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IPayoutHook {
    function onPayout(uint256 amount, bytes calldata data) external;
}
