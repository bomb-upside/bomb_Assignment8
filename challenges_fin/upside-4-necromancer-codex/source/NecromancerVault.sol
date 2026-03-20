// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {NecromancerRoute} from "./NecromancerRoute.sol";

contract NecromancerVault is NecromancerRoute {
    error StageRequired();
    error InvalidObservation();

    bytes32 public seed;

    bytes32 private _root;
    bytes32[] private _trail;
    address private _shadowOwner;
    bytes32 private _ledgerKey;
    mapping(bytes32 => bytes32) private _ledger;

    bool public rootObserved;
    bool public ledgerObserved;
    bool public observed;

    bytes32 public rootBranchDigest;
    bytes32 public ledgerBranchDigest;
    bytes32 public observationDigest;
    address public lastOrigin;

    function initialize(address learner_, bytes32 seed_) external {
        _initializeRoute(learner_);
        seed = seed_;
        _root = keccak256(abi.encodePacked(seed_, "ROOT"));
        _trail.push(keccak256(abi.encodePacked(seed_, "TRAIL_0")));
        _trail.push(keccak256(abi.encodePacked(seed_, "TRAIL_1")));
        _shadowOwner = address(uint160(uint256(keccak256(abi.encodePacked(seed_, "SHADOW")))));
        _ledgerKey = keccak256(abi.encodePacked(seed_, "LEDGER_KEY"));
        _ledger[_ledgerKey] = keccak256(abi.encodePacked(seed_, "LEDGER_VALUE_0"));
    }

    function peek(bytes32 slot) external view learnerRouteOnly returns (bytes32 word) {
        assembly {
            word := sload(slot)
        }
    }

    function observeRoot(bytes32 digest) external learnerRouteOnly {
        if (rootObserved || observed) revert StageRequired();

        (bytes32 rootWord, bytes32 trail0, bytes32 shadowWord) = _captureRootFrame();
        bytes32 expected =
            keccak256(abi.encodePacked(rootWord, trail0, shadowWord, msg.sender, uint256(0x01)));
        if (digest != expected) revert InvalidObservation();

        rootObserved = true;
        rootBranchDigest = keccak256(abi.encodePacked(expected, seed, msg.sender, uint256(0x02)));
        lastOrigin = tx.origin;
    }

    function observeLedger(bytes32 digest) external learnerRouteOnly {
        if (ledgerObserved || observed) revert StageRequired();

        (bytes32 ledgerKeyWord, bytes32 ledgerValue) = _captureLedgerFrame();
        bytes32 expected =
            keccak256(abi.encodePacked(ledgerKeyWord, ledgerValue, msg.sender, uint256(0x11)));
        if (digest != expected) revert InvalidObservation();

        ledgerObserved = true;
        ledgerBranchDigest = keccak256(abi.encodePacked(expected, seed, msg.sender, uint256(0x12)));
        lastOrigin = tx.origin;
    }

    function sealObservation(bytes32 digest) external learnerRouteOnly {
        if (observed || !rootObserved || !ledgerObserved) revert StageRequired();

        (bytes32 rootWord, bytes32 trail0, bytes32 shadowWord) = _captureRootFrame();
        (bytes32 ledgerKeyWord, bytes32 ledgerValue) = _captureLedgerFrame();
        bytes32 expected = keccak256(
            abi.encodePacked(
                rootBranchDigest,
                ledgerBranchDigest,
                rootWord,
                trail0,
                shadowWord,
                ledgerKeyWord,
                ledgerValue,
                msg.sender,
                uint256(0x21)
            )
        );
        if (digest != expected) revert InvalidObservation();

        observed = true;
        observationDigest = expected;
        lastOrigin = tx.origin;
    }

    function _captureRootFrame() internal view returns (bytes32 rootWord, bytes32 trail0, bytes32 shadowWord) {
        bytes32 dynamicBase = keccak256(abi.encode(uint256(3)));
        assembly {
            rootWord := sload(2)
            trail0 := sload(dynamicBase)
            shadowWord := sload(4)
        }
    }

    function _captureLedgerFrame() internal view returns (bytes32 ledgerKeyWord, bytes32 ledgerValue) {
        ledgerKeyWord = _ledgerKey;
        bytes32 ledgerSlot = keccak256(abi.encode(ledgerKeyWord, uint256(6)));
        assembly {
            ledgerValue := sload(ledgerSlot)
        }
    }
}
