// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

contract VentusMaker {
    error NotController(address caller);
    error CallFailed();

    address public immutable controller;

    constructor(address controller_) {
        controller = controller_;
    }

    modifier onlyController() {
        if (msg.sender != controller) revert NotController(msg.sender);
        _;
    }

    function exec(address target, bytes calldata data) external onlyController returns (bytes memory result) {
        (bool ok, bytes memory ret) = target.call(data);
        if (!ok) revert CallFailed();
        return ret;
    }
}
