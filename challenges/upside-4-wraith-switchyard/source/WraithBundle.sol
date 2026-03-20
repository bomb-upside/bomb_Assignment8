// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {
    IWraithKernel,
    IWraithSurvey,
    IWraithContextLogic,
    IWraithContextProxy,
    IWraithGate
} from "./WraithInterfaces.sol";

contract WraithBundle {
    address public immutable learner;
    uint256 public immutable targetValue;
    address public immutable kernel;
    address public immutable survey;
    address public immutable logic;
    address public immutable proxy;
    address public immutable gate;

    constructor(
        address learner_,
        uint256 targetValue_,
        address kernel_,
        address survey_,
        address logic_,
        address proxy_,
        address gate_
    ) {
        learner = learner_;
        targetValue = targetValue_;
        kernel = kernel_;
        survey = survey_;
        logic = logic_;
        proxy = proxy_;
        gate = gate_;
    }

    function components() external view returns (address, address, address, address, address) {
        return (kernel, survey, logic, proxy, gate);
    }

    function routeAnchor(address expectedOrigin) external view returns (bytes32) {
        address operator = IWraithKernel(kernel).operator();

        bytes32 kernelAnchor = _kernelAnchor(operator);
        if (kernelAnchor == bytes32(0)) return bytes32(0);

        bytes32 surveyAnchor = _surveyAnchor();
        if (surveyAnchor == bytes32(0)) return bytes32(0);

        bytes32 contextAnchor = _contextAnchor(expectedOrigin, operator);
        if (contextAnchor == bytes32(0)) return bytes32(0);

        bytes32 gateAnchor = _gateAnchor();
        if (gateAnchor == bytes32(0)) return bytes32(0);

        return keccak256(abi.encodePacked(kernelAnchor, surveyAnchor, contextAnchor, gateAnchor, expectedOrigin, uint256(0x01)));
    }

    function _kernelAnchor(address operator) internal view returns (bytes32) {
        IWraithKernel kernel_ = IWraithKernel(kernel);
        if (!_kernelEntry(operator)) return bytes32(0);
        if (!_kernelSpan(kernel_)) return bytes32(0);
        if (!_kernelSeal(kernel_)) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                operator,
                kernel_.auditDigest(),
                kernel_.staticDigest(),
                kernel_.pulseDigest(),
                kernel_.finalDigest(),
                kernel_.stateKey(),
                uint256(0x11)
            )
        );
    }

    function _surveyAnchor() internal view returns (bytes32) {
        IWraithSurvey survey_ = IWraithSurvey(survey);
        if (!_surveyCommitment(survey_)) return bytes32(0);
        if (!_surveyDispatch(survey_)) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                survey_.surveyDigest(),
                survey_.surveyTrace(),
                survey_.dispatchDigest(),
                survey_.dispatchMask(),
                survey_.liveTarget(),
                uint256(0x21)
            )
        );
    }

    function _contextAnchor(address expectedOrigin, address operator) internal view returns (bytes32) {
        IWraithContextLogic logic_ = IWraithContextLogic(logic);
        IWraithContextProxy proxy_ = IWraithContextProxy(proxy);
        uint256 directValue = targetValue ^ uint256(0xBEEF);

        bytes32 expectedDirectTrace = keccak256(abi.encodePacked(operator, expectedOrigin, directValue, false));
        bytes32 expectedDelegateTrace = keccak256(abi.encodePacked(operator, expectedOrigin, targetValue, true));

        if (!_contextEntry(logic_, proxy_, expectedOrigin)) return bytes32(0);
        if (!_contextSpan(logic_, proxy_, directValue)) return bytes32(0);
        if (!_contextActors(logic_, proxy_, expectedOrigin, operator)) return bytes32(0);
        if (!_contextSeal(logic_, proxy_, expectedDirectTrace, expectedDelegateTrace)) return bytes32(0);

        return keccak256(
            abi.encodePacked(
                logic_.contextDigest(),
                proxy_.contextDigest(),
                logic_.stageTicket(),
                proxy_.stageTicket(),
                logic_.armedDigest(),
                proxy_.armedDigest(),
                expectedDirectTrace,
                expectedDelegateTrace,
                uint256(0x31)
            )
        );
    }

    function _gateAnchor() internal view returns (bytes32) {
        IWraithGate gate_ = IWraithGate(gate);
        address courier = gate_.courier();
        if (!_gateSpan(gate_)) return bytes32(0);
        if (!_gateSeal(gate_, courier)) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                gate_.openDigest(),
                gate_.windowDigest(),
                gate_.windowMarker(),
                gate_.stagedCursor(),
                courier,
                gate_.entrySize(),
                uint256(0x41)
            )
        );
    }

    function _kernelEntry(address operator) internal view returns (bool) {
        if (operator == address(0)) return false;
        return operator.code.length > 0;
    }

    function _kernelSpan(IWraithKernel kernel_) internal view returns (bool) {
        if (!kernel_.auditSeen()) return false;
        if (!kernel_.staticSeen()) return false;
        return kernel_.delegateSeen();
    }

    function _kernelSeal(IWraithKernel kernel_) internal view returns (bool) {
        if (!kernel_.settled()) return false;
        return kernel_.stateKey() == kernel_.expectedStateKey();
    }

    function _surveyCommitment(IWraithSurvey survey_) internal view returns (bool) {
        if (!survey_.surveyCommitted()) return false;
        if (!survey_.usedSilent()) return false;
        if (!survey_.usedPrecompile()) return false;
        return survey_.usedLive();
    }

    function _surveyDispatch(IWraithSurvey survey_) internal view returns (bool) {
        return survey_.dispatchComplete();
    }

    function _contextEntry(
        IWraithContextLogic logic_,
        IWraithContextProxy proxy_,
        address expectedOrigin
    ) internal view returns (bool) {
        if (logic_.owner() != expectedOrigin) return false;
        if (proxy_.owner() != expectedOrigin) return false;
        return proxy_.implementation() == logic;
    }

    function _contextSpan(
        IWraithContextLogic logic_,
        IWraithContextProxy proxy_,
        uint256 directValue
    ) internal view returns (bool) {
        if (!logic_.usedDirectPath()) return false;
        if (!proxy_.usedDelegatePath()) return false;
        if (logic_.value() != directValue) return false;
        return proxy_.value() == targetValue;
    }

    function _contextActors(
        IWraithContextLogic logic_,
        IWraithContextProxy proxy_,
        address expectedOrigin,
        address operator
    ) internal view returns (bool) {
        if (logic_.seenSender() != operator) return false;
        if (proxy_.seenSender() != operator) return false;
        if (logic_.seenOrigin() != expectedOrigin) return false;
        if (proxy_.seenOrigin() != expectedOrigin) return false;
        if (logic_.writeNonce() < 1) return false;
        return proxy_.writeNonce() >= 1;
    }

    function _contextSeal(
        IWraithContextLogic logic_,
        IWraithContextProxy proxy_,
        bytes32 expectedDirectTrace,
        bytes32 expectedDelegateTrace
    ) internal view returns (bool) {
        if (logic_.lastTraceHash() != expectedDirectTrace) return false;
        return proxy_.lastTraceHash() == expectedDelegateTrace;
    }

    function _gateSpan(IWraithGate gate_) internal view returns (bool) {
        if (!gate_.surveyFailed()) return false;
        if (!gate_.bound()) return false;
        if (!gate_.constructorPassed()) return false;
        return gate_.windowSealed();
    }

    function _gateSeal(IWraithGate gate_, address courier) internal view returns (bool) {
        if (courier == address(0)) return false;
        if (courier.code.length == 0) return false;
        return gate_.entrySize() == 0;
    }
}
