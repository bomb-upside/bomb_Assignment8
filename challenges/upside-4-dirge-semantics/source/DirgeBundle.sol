// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IDirgeArithmetic, IDirgeRevert} from "./DirgeInterfaces.sol";

contract DirgeBundle {
    address public immutable learner;
    address public immutable meter;
    address public immutable chorus;
    address public immutable oracle;

    constructor(address learner_, address arithmetic_, address revertModule_, address probe_) {
        learner = learner_;
        meter = arithmetic_;
        chorus = revertModule_;
        oracle = probe_;
    }

    function relics() external view returns (address, address, address) {
        return (meter, chorus, oracle);
    }

    function routeAnchor(address expectedOrigin) external view returns (bytes32) {
        address operator = IDirgeArithmetic(meter).conductor();

        bytes32 entryAnchor = _entryAnchor(operator);
        if (entryAnchor == bytes32(0)) return bytes32(0);

        bytes32 participantAnchor = _participantAnchor(expectedOrigin, operator);
        if (participantAnchor == bytes32(0)) return bytes32(0);

        bytes32 arithmeticAnchor = _arithmeticAnchor();
        if (arithmeticAnchor == bytes32(0)) return bytes32(0);

        bytes32 revertAnchor = _revertAnchor();
        if (revertAnchor == bytes32(0)) return bytes32(0);

        bytes32 couplingAnchor = _couplingAnchor();
        if (couplingAnchor == bytes32(0)) return bytes32(0);

        return keccak256(
            abi.encodePacked(entryAnchor, participantAnchor, arithmeticAnchor, revertAnchor, couplingAnchor, uint256(0x01))
        );
    }

    function _entryAnchor(address operator) internal view returns (bytes32) {
        if (operator == address(0)) return bytes32(0);
        if (operator.code.length == 0) return bytes32(0);
        return keccak256(abi.encodePacked(operator, uint256(0x11)));
    }

    function _participantAnchor(address expectedOrigin, address operator) internal view returns (bytes32) {
        IDirgeArithmetic arithmetic_ = IDirgeArithmetic(meter);
        IDirgeRevert revert_ = IDirgeRevert(chorus);
        if (expectedOrigin != learner) return bytes32(0);
        if (arithmetic_.learner() != expectedOrigin) return bytes32(0);
        if (revert_.learner() != expectedOrigin) return bytes32(0);
        if (revert_.conductor() != operator) return bytes32(0);
        return keccak256(abi.encodePacked(expectedOrigin, operator, uint256(0x21)));
    }

    function _arithmeticAnchor() internal view returns (bytes32) {
        IDirgeArithmetic arithmetic_ = IDirgeArithmetic(meter);
        if (arithmetic_.choir() != chorus) return bytes32(0);
        if (arithmetic_.emberLatch() == bytes32(0)) return bytes32(0);
        if (arithmetic_.ashLatch() == bytes32(0)) return bytes32(0);
        if (arithmetic_.choirNote() == bytes32(0)) return bytes32(0);
        if (arithmetic_.hushLatch() == bytes32(0)) return bytes32(0);
        if (arithmetic_.checkedCallCount() == 0) return bytes32(0);
        if (arithmetic_.uncheckedCallCount() == 0) return bytes32(0);
        if (!arithmetic_.ashUsed()) return bytes32(0);
        if (arithmetic_.ashTurns() == 0) return bytes32(0);
        if (!arithmetic_.ashCrestRaised()) return bytes32(0);
        if (!arithmetic_.emberCrowned()) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                arithmetic_.emberLatch(),
                arithmetic_.ashLatch(),
                arithmetic_.choirNote(),
                arithmetic_.hushLatch(),
                arithmetic_.ashCrest(),
                arithmetic_.checkedCallCount(),
                arithmetic_.uncheckedCallCount(),
                arithmetic_.ashTurns(),
                uint256(0x31)
            )
        );
    }

    function _revertAnchor() internal view returns (bytes32) {
        IDirgeRevert revert_ = IDirgeRevert(chorus);
        if (revert_.meter() != meter) return bytes32(0);
        if (revert_.oracle() != oracle) return bytes32(0);
        if (!revert_.heardBrass()) return bytes32(0);
        if (!revert_.heardVelvet()) return bytes32(0);
        if (!revert_.brassExact()) return bytes32(0);
        if (!revert_.rawChorus()) return bytes32(0);
        if (!revert_.typedChorus()) return bytes32(0);
        if (!revert_.velvetPair()) return bytes32(0);
        if (!revert_.versePair()) return bytes32(0);
        if (!revert_.hushed()) return bytes32(0);
        if (revert_.brassCode() != 0x11) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                revert_.brassNote(),
                revert_.velvetNote(),
                revert_.chorusNote(),
                revert_.scoreNote(),
                revert_.hushNote(),
                revert_.codaNote(),
                revert_.brassCode(),
                uint256(0x41)
            )
        );
    }

    function _couplingAnchor() internal view returns (bytes32) {
        IDirgeArithmetic arithmetic_ = IDirgeArithmetic(meter);
        IDirgeRevert revert_ = IDirgeRevert(chorus);
        if (revert_.lastOracle() != oracle) return bytes32(0);
        if (revert_.brassNote() == bytes32(0)) return bytes32(0);
        if (revert_.velvetNote() == bytes32(0)) return bytes32(0);
        if (revert_.chorusNote() == bytes32(0)) return bytes32(0);
        if (revert_.scoreNote() == bytes32(0)) return bytes32(0);
        if (revert_.hushNote() == bytes32(0)) return bytes32(0);
        if (revert_.codaNote() == bytes32(0)) return bytes32(0);
        if (arithmetic_.ashCrest() == bytes32(0)) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                revert_.lastOracle(),
                revert_.brassNote(),
                revert_.velvetNote(),
                revert_.chorusNote(),
                revert_.scoreNote(),
                revert_.hushNote(),
                revert_.codaNote(),
                arithmetic_.ashCrest(),
                uint256(0x51)
            )
        );
    }
}
