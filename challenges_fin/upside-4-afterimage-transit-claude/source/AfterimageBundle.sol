// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IAfterimageReturndata, IAfterimageTransient} from "./AfterimageInterfaces.sol";

contract AfterimageBundle {
    address public immutable learner;
    address public immutable wakeModule;
    address public immutable shadeModule;

    constructor(address learner_, address returndataModule_, address transientModule_) {
        learner = learner_;
        wakeModule = returndataModule_;
        shadeModule = transientModule_;
    }

    function components() external view returns (address, address) {
        return (wakeModule, shadeModule);
    }

    function routeAnchor(address expectedOrigin) external view returns (bytes32) {
        address usher = IAfterimageReturndata(wakeModule).usher();
        bytes32 entryAnchor = _entryAnchor(usher);
        if (entryAnchor == bytes32(0)) return bytes32(0);

        bytes32 participantAnchor = _participantAnchor(expectedOrigin, usher);
        if (participantAnchor == bytes32(0)) return bytes32(0);

        bytes32 returndataAnchor = _returndataAnchor();
        if (returndataAnchor == bytes32(0)) return bytes32(0);

        bytes32 transientAnchor = _transientAnchor();
        if (transientAnchor == bytes32(0)) return bytes32(0);

        bytes32 couplingAnchor = _couplingAnchor();
        if (couplingAnchor == bytes32(0)) return bytes32(0);

        return keccak256(abi.encodePacked(entryAnchor, participantAnchor, returndataAnchor, transientAnchor, couplingAnchor, uint256(0x01)));
    }

    function _entryAnchor(address usher) internal view returns (bytes32) {
        if (usher == address(0)) return bytes32(0);
        if (usher.code.length == 0) return bytes32(0);
        return keccak256(abi.encodePacked(usher, uint256(0x11)));
    }

    function _participantAnchor(address expectedOrigin, address usher) internal view returns (bytes32) {
        IAfterimageReturndata returndata_ = IAfterimageReturndata(wakeModule);
        IAfterimageTransient transient_ = IAfterimageTransient(shadeModule);
        if (expectedOrigin != learner) return bytes32(0);
        if (returndata_.learner() != expectedOrigin) return bytes32(0);
        if (transient_.learner() != expectedOrigin) return bytes32(0);
        if (returndata_.usher() != usher) return bytes32(0);
        if (transient_.usher() != usher) return bytes32(0);
        return keccak256(abi.encodePacked(expectedOrigin, usher, uint256(0x21)));
    }

    function _returndataAnchor() internal view returns (bytes32) {
        IAfterimageReturndata returndata_ = IAfterimageReturndata(wakeModule);
        if (returndata_.shadeModule() != shadeModule) return bytes32(0);
        if (!returndata_.sawCapRevert()) return bytes32(0);
        if (returndata_.oversizeProbeCount() == 0) return bytes32(0);
        if (returndata_.boundedCaptureCount() == 0) return bytes32(0);
        if (returndata_.observedOversizeFingerprint() != returndata_.wakeFingerprint()) return bytes32(0);
        if (returndata_.copiedReturndataHash() != returndata_.spoolHash()) return bytes32(0);
        if (returndata_.copiedReturndataSize() != returndata_.expectedReturndataSize()) return bytes32(0);
        if (returndata_.copiedReturndataSize() > returndata_.cap()) return bytes32(0);
        if (returndata_.lacquerMark() == bytes32(0)) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                returndata_.veilGlyph(),
                returndata_.surveyCommit(),
                returndata_.spoolGlyph(),
                returndata_.stagedCopyHash(),
                returndata_.copiedReturndataHash(),
                returndata_.copiedReturndataSize(),
                returndata_.lacquerMark(),
                uint256(0x31)
            )
        );
    }

    function _transientAnchor() internal view returns (bytes32) {
        IAfterimageTransient transient_ = IAfterimageTransient(shadeModule);
        if (transient_.wakeModule() != wakeModule) return bytes32(0);
        if (transient_.nonce() < 6) return bytes32(0);
        if (!transient_.sawVelvet()) return bytes32(0);
        if (!transient_.heardEcho()) return bytes32(0);
        if (!transient_.lanternPinned()) return bytes32(0);
        if (!transient_.lanternSnuffed()) return bytes32(0);
        if (transient_.successMask() != 0x0F) return bytes32(0);
        if (transient_.nightMark() == bytes32(0)) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                transient_.ribbonKnot(),
                transient_.glassMark(),
                transient_.echoMark(),
                transient_.lanternMark(),
                transient_.nightMark(),
                transient_.successMask(),
                transient_.nonce(),
                uint256(0x41)
            )
        );
    }

    function _couplingAnchor() internal view returns (bytes32) {
        IAfterimageReturndata returndata_ = IAfterimageReturndata(wakeModule);
        IAfterimageTransient transient_ = IAfterimageTransient(shadeModule);
        if (returndata_.ribbonRoute() == bytes32(0)) return bytes32(0);
        if (transient_.ribbonRoute() == bytes32(0)) return bytes32(0);
        if (returndata_.surveyCommit() == bytes32(0)) return bytes32(0);
        if (transient_.echoMark() == bytes32(0)) return bytes32(0);
        if (transient_.lanternMark() == bytes32(0)) return bytes32(0);
        if (returndata_.spoolGlyph() == bytes32(0)) return bytes32(0);
        if (transient_.ribbonKnot() == bytes32(0)) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                returndata_.ribbonRoute(),
                transient_.ribbonRoute(),
                returndata_.surveyCommit(),
                transient_.echoMark(),
                transient_.lanternMark(),
                returndata_.spoolGlyph(),
                transient_.ribbonKnot(),
                uint256(0x51)
            )
        );
    }
}
