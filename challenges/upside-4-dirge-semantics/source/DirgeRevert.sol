// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {DirgeRoute} from "./DirgeRoute.sol";
import {IDirgeArithmetic, IDirgeProbe} from "./DirgeInterfaces.sol";

contract DirgeRevert is DirgeRoute {
    error InvalidSemantics();
    error InvalidProbe(address expected, address actual);

    uint256 private constant _PANIC_OVERFLOW_CODE = 0x11;
    uint256 private constant _CUSTOM_CODE = 1;

    address public meter;
    address public oracle;
    address public conductor;
    address public lastOracle;

    bool public heardBrass;
    bool public heardVelvet;
    bool public brassExact;
    bool public rawChorus;
    bool public typedChorus;
    bool public velvetPair;
    bool public versePair;
    bool public hushed;

    uint256 public brassCode;
    uint8 public rawMask;
    uint8 public choirMask;

    bytes32 public brassNote;
    bytes32 public velvetNote;
    bytes32 public chorusNote;
    bytes32 public scoreNote;
    bytes32 public hushNote;
    bytes32 public codaNote;
    bytes32 public brassEcho;
    bytes32 public velvetEcho;

    function initialize(address learner_, address arithmetic_, address expectedProbe_) external {
        _initializeRoute(learner_);
        meter = arithmetic_;
        oracle = expectedProbe_;
    }

    function sipBrass(bytes32 clue) external learnerRouteOnly {
        _seatConductor(oracle);
        if (rawChorus || (rawMask & 0x01) != 0 || IDirgeArithmetic(meter).choirNote() == bytes32(0)) {
            revert InvalidSemantics();
        }

        (bytes4 selector, uint256 code) = _uncorkBrass();
        bytes32 expectedClue =
            keccak256(abi.encodePacked(selector, code, IDirgeArithmetic(meter).choirNote(), msg.sender, oracle, uint256(0x31)));
        if (clue != expectedClue) revert InvalidSemantics();

        heardBrass = true;
        brassCode = code;
        brassNote = keccak256(abi.encodePacked(expectedClue, selector, code, address(this), uint256(0x32)));
        rawMask |= 0x01;
    }

    function sipVelvet(bytes32 clue) external learnerRouteOnly {
        _seatConductor(oracle);
        if (rawChorus || (rawMask & 0x02) != 0 || IDirgeArithmetic(meter).choirNote() == bytes32(0)) {
            revert InvalidSemantics();
        }

        (bytes4 selector, uint256 code) = _uncorkVelvet();
        if (code != _CUSTOM_CODE) revert InvalidSemantics();

        bytes32 expectedClue =
            keccak256(abi.encodePacked(selector, code, IDirgeArithmetic(meter).choirNote(), msg.sender, oracle, uint256(0x41)));
        if (clue != expectedClue) revert InvalidSemantics();

        heardVelvet = true;
        velvetNote = keccak256(abi.encodePacked(expectedClue, selector, code, address(this), uint256(0x42)));
        rawMask |= 0x02;
    }

    function braidStatic(bytes32 clue) external learnerRouteOnly {
        _seatConductor(oracle);
        if (rawMask != 0x03 || rawChorus) revert InvalidSemantics();

        bytes32 expectedClue = keccak256(
            abi.encodePacked(brassNote, velvetNote, brassCode, IDirgeArithmetic(meter).emberLatch(), msg.sender, uint256(0x52))
        );
        if (clue != expectedClue) revert InvalidSemantics();

        rawChorus = true;
        chorusNote =
            keccak256(abi.encodePacked(expectedClue, brassNote, velvetNote, IDirgeArithmetic(meter).ashLatch(), uint256(0x53)));
    }

    function echoBrass(bytes32 clue) external learnerRouteOnly {
        _seatConductor(oracle);
        if (!rawChorus || versePair || (choirMask & 0x01) != 0) revert InvalidSemantics();

        uint256 code = _polishBrass();
        bytes32 expectedClue =
            keccak256(abi.encodePacked(chorusNote, code, brassNote, IDirgeArithmetic(meter).ashLatch(), msg.sender, uint256(0x61)));
        if (clue != expectedClue) revert InvalidSemantics();

        typedChorus = true;
        brassExact = true;
        brassCode = code;
        brassEcho = keccak256(abi.encodePacked(expectedClue, brassNote, chorusNote, uint256(0x62)));
        choirMask |= 0x01;
        _stitchScore();
    }

    function echoVelvet(bytes32 clue) external learnerRouteOnly {
        _seatConductor(oracle);
        if (!rawChorus || versePair || (choirMask & 0x02) != 0) revert InvalidSemantics();

        (bytes4 selector, uint256 code) = _uncorkVelvet();
        if (code != _CUSTOM_CODE) revert InvalidSemantics();

        bytes32 expectedClue = keccak256(
            abi.encodePacked(chorusNote, velvetNote, selector, code, IDirgeArithmetic(meter).choirNote(), msg.sender, uint256(0x63))
        );
        if (clue != expectedClue) revert InvalidSemantics();

        velvetPair = true;
        velvetEcho = keccak256(abi.encodePacked(expectedClue, velvetNote, chorusNote, uint256(0x64)));
        choirMask |= 0x02;
        _stitchScore();
    }

    function weighVerse(uint256 input, bytes32 clue) external learnerRouteOnly {
        _seatConductor(oracle);
        IDirgeArithmetic arithmetic_ = IDirgeArithmetic(meter);
        if (
            !rawChorus || choirMask != 0x03 || versePair || arithmetic_.checkedCallCount() == 0
                || arithmetic_.uncheckedCallCount() == 0 || !arithmetic_.ashUsed() || arithmetic_.ashTurns() == 0
        ) {
            revert InvalidSemantics();
        }
        if (input != arithmetic_.emberLoad()) revert InvalidSemantics();

        uint256 output = _liftVerse(input);
        bytes32 expectedClue =
            keccak256(abi.encodePacked(hushNote, input, output, scoreNote, arithmetic_.ashCrest(), msg.sender, uint256(0x74)));
        if (clue != expectedClue) revert InvalidSemantics();

        versePair = true;
        codaNote = keccak256(abi.encodePacked(expectedClue, output, hushNote, arithmetic_.hushLatch(), uint256(0x75)));
    }

    function hushVerse(bytes32 clue) external learnerRouteOnly {
        _seatConductor(oracle);
        if (!versePair || hushed) revert InvalidSemantics();

        bytes32 expectedClue =
            keccak256(abi.encodePacked(codaNote, brassCode, oracle, IDirgeArithmetic(meter).hushLatch(), msg.sender, uint256(0x96)));
        if (clue != expectedClue) revert InvalidSemantics();

        hushed = true;
    }

    function _stitchScore() internal {
        if (choirMask != 0x03) {
            return;
        }
        scoreNote = keccak256(
            abi.encodePacked(brassEcho, velvetEcho, chorusNote, IDirgeArithmetic(meter).choirNote(), uint256(0x71))
        );
        hushNote = keccak256(
            abi.encodePacked(scoreNote, brassEcho, velvetEcho, IDirgeArithmetic(meter).hushLatch(), msg.sender, uint256(0x72))
        );
    }

    function _seatConductor(address probe) internal {
        if (probe != oracle) revert InvalidProbe(oracle, probe);
        if (conductor == address(0)) {
            conductor = msg.sender;
        } else if (conductor != msg.sender) {
            revert InvalidSemantics();
        }
        lastOracle = probe;
    }

    function _uncorkBrass() internal returns (bytes4 selector, uint256 code) {
        (bool panicOk, bytes memory panicData) =
            oracle.call(abi.encodeWithSelector(IDirgeProbe.triggerPanic.selector, type(uint256).max));
        if (panicOk || panicData.length < 36) revert InvalidSemantics();

        selector = bytes4(panicData);
        assembly {
            code := mload(add(panicData, 0x24))
        }
        if (code != _PANIC_OVERFLOW_CODE) revert InvalidSemantics();
    }

    function _uncorkVelvet() internal returns (bytes4 selector, uint256 code) {
        (bool customOk, bytes memory customData) = oracle.call(abi.encodeWithSelector(IDirgeProbe.triggerCustom.selector));
        if (customOk || customData.length < 36) revert InvalidSemantics();

        selector = bytes4(customData);
        assembly {
            code := mload(add(customData, 0x24))
        }
    }

    function _polishBrass() internal returns (uint256 code) {
        try IDirgeProbe(oracle).triggerPanic(type(uint256).max) returns (uint256) {
            revert InvalidSemantics();
        } catch Panic(uint256 panicCodeValue) {
            if (panicCodeValue != _PANIC_OVERFLOW_CODE) revert InvalidSemantics();
            return panicCodeValue;
        } catch {
            revert InvalidSemantics();
        }
    }

    function _liftVerse(uint256 input) internal returns (uint256 output) {
        (bool ok, bytes memory data) = oracle.call(abi.encodeWithSelector(IDirgeProbe.triggerPanic.selector, input));
        if (!ok || data.length < 32) revert InvalidSemantics();
        output = abi.decode(data, (uint256));
    }
}
