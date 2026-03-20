// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {DirgeRoute} from "./DirgeRoute.sol";
import {IDirgeRevert} from "./DirgeInterfaces.sol";

contract DirgeArithmetic is DirgeRoute {
    error StageRequired();
    error ZeroAmount();
    error BadStep();
    error InvalidMemo();
    error ChoirAlreadyInvited();

    bytes32 public seed;
    address public choir;
    address public conductor;

    uint256 public counter;
    uint256 public emberLoad;
    uint256 public ashTurns;
    uint256 public checkedCallCount;
    uint256 public uncheckedCallCount;

    bool public ashUsed;
    bool public ashCrestRaised;
    bool public emberCrowned;

    bytes32 public emberLatch;
    bytes32 public ashLatch;
    bytes32 public choirNote;
    bytes32 public hushLatch;
    bytes32 public ashCrest;
    bytes32 public emberGlyph;
    bytes32 public ashGlyph;

    uint256 public stagedEmber;
    uint256 public stagedAsh;

    function initialize(address learner_, bytes32 seed_) external {
        _initializeRoute(learner_);
        seed = seed_;
        counter = (uint256(seed_) % 97) + 3;
    }

    function inviteChoir(address choir_) external {
        if (choir != address(0)) revert ChoirAlreadyInvited();
        choir = choir_;
    }

    function hum(bytes32 salt) external learnerRouteOnly {
        _bindConductor();
        if (choirNote != bytes32(0)) revert StageRequired();

        emberLatch = keccak256(abi.encodePacked(seed, salt, msg.sender, address(this), uint256(0x01)));
        ashLatch = keccak256(abi.encodePacked(seed, salt, msg.sender, address(this), uint256(0x02)));
        choirNote = keccak256(abi.encodePacked(emberLatch, ashLatch, counter, msg.sender, address(this), uint256(0x03)));
        _refreshHushLatch();
    }

    function laceEmber(uint256 amount, bytes32 memo) external learnerRouteOnly {
        _assertAdvanceRoute(amount);
        if (choirNote == bytes32(0) || stagedEmber != 0 || checkedCallCount != 0) revert StageRequired();

        bytes32 expectedMemo =
            keccak256(abi.encodePacked(emberLatch, choirNote, amount, msg.sender, uint256(0x11)));
        if (memo != expectedMemo) revert InvalidMemo();

        emberGlyph = keccak256(abi.encodePacked(expectedMemo, amount, msg.sender, address(this), uint256(0x12)));
        stagedEmber = amount;
        emberLatch = emberGlyph;
        _refreshHushLatch();
    }

    function laceAsh(uint256 amount, bytes32 memo) external learnerRouteOnly {
        _assertAdvanceRoute(amount);
        if (choirNote == bytes32(0) || stagedAsh != 0 || uncheckedCallCount != 0) revert StageRequired();

        bytes32 expectedMemo =
            keccak256(abi.encodePacked(ashLatch, choirNote, amount, msg.sender, uint256(0x21)));
        if (memo != expectedMemo) revert InvalidMemo();

        ashGlyph = keccak256(abi.encodePacked(expectedMemo, amount, msg.sender, address(this), uint256(0x22)));
        stagedAsh = amount;
        ashLatch = ashGlyph;
        _refreshHushLatch();
    }

    function ringEmber(bytes32 memo) external learnerRouteOnly {
        if (msg.sender != conductor) revert BadStep();
        if (stagedEmber == 0 || checkedCallCount != 0) revert StageRequired();

        bytes32 expectedMemo =
            keccak256(abi.encodePacked(emberGlyph, stagedEmber, checkedCallCount, choirNote, msg.sender, uint256(0x13)));
        if (memo != expectedMemo) revert InvalidMemo();

        uint256 beforeCounter = counter;
        counter += stagedEmber;
        checkedCallCount += 1;
        emberLoad += stagedEmber;
        emberLatch = keccak256(abi.encodePacked(beforeCounter, counter, stagedEmber, expectedMemo, address(this), uint256(0x14)));
        choirNote = keccak256(abi.encodePacked(choirNote, beforeCounter, counter, stagedEmber, emberLatch, address(this)));
        stagedEmber = 0;
        emberGlyph = bytes32(0);
        _refreshHushLatch();
    }

    function ringAsh(bytes32 memo) external learnerRouteOnly {
        if (msg.sender != conductor) revert BadStep();
        if (stagedAsh == 0 || uncheckedCallCount != 0) revert StageRequired();

        bytes32 expectedMemo =
            keccak256(abi.encodePacked(ashGlyph, stagedAsh, uncheckedCallCount, choirNote, msg.sender, uint256(0x23)));
        if (memo != expectedMemo) revert InvalidMemo();

        uint256 beforeCounter = counter;
        unchecked {
            counter += stagedAsh;
        }
        uint256 afterCounter = counter;
        if (afterCounter < beforeCounter) {
            ashTurns += 1;
        }

        uncheckedCallCount += 1;
        ashUsed = true;
        ashCrest = keccak256(abi.encodePacked(beforeCounter, afterCounter, stagedAsh, expectedMemo, address(this), uint256(0x24)));
        ashLatch = keccak256(abi.encodePacked(beforeCounter, afterCounter, stagedAsh, expectedMemo, address(this), uint256(0x25)));
        choirNote = keccak256(abi.encodePacked(choirNote, beforeCounter, afterCounter, stagedAsh, ashLatch, address(this)));
        stagedAsh = 0;
        ashGlyph = bytes32(0);
        _refreshHushLatch();
    }

    function crownEmber(bytes32 memo) external learnerRouteOnly {
        if (msg.sender != conductor) revert BadStep();
        if (
            checkedCallCount == 0 || uncheckedCallCount == 0 || !ashUsed || ashTurns == 0 || emberCrowned
                || choir == address(0) || !IDirgeRevert(choir).hushed()
        ) {
            revert StageRequired();
        }

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                hushLatch,
                emberLatch,
                ashLatch,
                choirNote,
                ashCrest,
                IDirgeRevert(choir).codaNote(),
                msg.sender,
                uint256(0x33)
            )
        );
        if (memo != expectedMemo) revert InvalidMemo();

        ashCrestRaised = true;
        emberCrowned = true;
    }

    function _assertAdvanceRoute(uint256 amount) internal view {
        if (conductor == address(0) || msg.sender != conductor) revert BadStep();
        if (amount == 0) revert ZeroAmount();
    }

    function _bindConductor() internal {
        if (conductor == address(0)) {
            conductor = msg.sender;
            return;
        }
        if (conductor != msg.sender) revert BadStep();
    }

    function _refreshHushLatch() internal {
        hushLatch = keccak256(abi.encodePacked(emberLatch, ashLatch, choirNote, conductor, address(this), uint256(0x31)));
    }
}
