// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IVentusToken} from "./VentusToken.sol";

contract VentusVault {
    error SlotNotActive(
        address maker,
        address app,
        bytes32 strategyHash,
        address token
    );
    error VirtualBalanceInsufficient(uint256 balance, uint256 amount);

    struct VirtualSlot {
        uint256 amount;
        bool active;
    }

    mapping(address => mapping(address => mapping(bytes32 => mapping(address => VirtualSlot))))
        private _slots;

    event Shipped(
        address indexed maker,
        address indexed app,
        bytes32 indexed strategyHash,
        address token,
        uint256 amount
    );
    event Docked(
        address indexed maker,
        address indexed app,
        bytes32 indexed strategyHash,
        address token
    );
    event Pulled(
        address indexed maker,
        address indexed app,
        bytes32 indexed strategyHash,
        address token,
        uint256 amount,
        address to
    );
    event Pushed(
        address indexed maker,
        address indexed app,
        bytes32 indexed strategyHash,
        address token,
        uint256 amount,
        address from
    );

    function ship(
        address app,
        bytes32 strategyHash,
        address token,
        uint256 amount
    ) external {
        VirtualSlot storage slot = _slots[msg.sender][app][strategyHash][token];
        slot.amount = amount;
        slot.active = true;
        emit Shipped(msg.sender, app, strategyHash, token, amount);
    }

    function dock(address app, bytes32 strategyHash, address token) external {
        VirtualSlot storage slot = _slots[msg.sender][app][strategyHash][token];
        slot.active = false;
        emit Docked(msg.sender, app, strategyHash, token);
    }

    function safeBalance(
        address maker,
        address app,
        bytes32 strategyHash,
        address token
    ) external view returns (uint256 amount, bool active) {
        VirtualSlot storage slot = _slots[maker][app][strategyHash][token];
        return (slot.amount, slot.active);
    }

    function pull(
        address maker,
        bytes32 strategyHash,
        address token,
        uint256 amount,
        address to
    ) external {
        VirtualSlot storage slot = _slots[maker][msg.sender][strategyHash][
            token
        ];
        if (!slot.active)
            revert SlotNotActive(maker, msg.sender, strategyHash, token);
        if (slot.amount < amount)
            revert VirtualBalanceInsufficient(slot.amount, amount);

        unchecked {
            slot.amount -= amount;
        }

        require(IVentusToken(token).transferFrom(maker, to, amount), "ERR");
        emit Pulled(maker, msg.sender, strategyHash, token, amount, to);
    }

    function push(
        address maker,
        address app,
        bytes32 strategyHash,
        address token,
        uint256 amount
    ) external {
        VirtualSlot storage slot = _slots[maker][app][strategyHash][token];
        if (!slot.active) revert SlotNotActive(maker, app, strategyHash, token);

        slot.amount += amount;
        require(
            IVentusToken(token).transferFrom(msg.sender, maker, amount),
            "ERR"
        );
        emit Pushed(maker, app, strategyHash, token, amount, msg.sender);
    }
}
