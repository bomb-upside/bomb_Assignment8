// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IWraithKernel {
    function helper() external view returns (address);
    function operator() external view returns (address);
    function auditSeen() external view returns (bool);
    function staticSeen() external view returns (bool);
    function delegateSeen() external view returns (bool);
    function settled() external view returns (bool);
    function auditDigest() external view returns (bytes32);
    function staticDigest() external view returns (bytes32);
    function pulseDigest() external view returns (bytes32);
    function finalDigest() external view returns (bytes32);
    function stateKey() external view returns (bytes32);
    function expectedStateKey() external view returns (bytes32);
}

interface IWraithSurvey {
    function surveyCommitted() external view returns (bool);
    function usedSilent() external view returns (bool);
    function usedPrecompile() external view returns (bool);
    function usedLive() external view returns (bool);
    function dispatchComplete() external view returns (bool);
    function dispatchMask() external view returns (uint8);
    function surveyDigest() external view returns (bytes32);
    function surveyTrace() external view returns (bytes32);
    function dispatchDigest() external view returns (bytes32);
    function liveTarget() external view returns (address);
}

interface IWraithContextLogic {
    function implementation() external view returns (address);
    function owner() external view returns (address);
    function value() external view returns (uint256);
    function seenSender() external view returns (address);
    function seenOrigin() external view returns (address);
    function writeNonce() external view returns (uint256);
    function usedDirectPath() external view returns (bool);
    function contextDigest() external view returns (bytes32);
    function choiceWindow() external view returns (uint256);
    function stageTicket() external view returns (bytes32);
    function armedDigest() external view returns (bytes32);
    function lastTraceHash() external view returns (bytes32);
}

interface IWraithContextProxy {
    function implementation() external view returns (address);
    function owner() external view returns (address);
    function value() external view returns (uint256);
    function seenSender() external view returns (address);
    function seenOrigin() external view returns (address);
    function writeNonce() external view returns (uint256);
    function usedDelegatePath() external view returns (bool);
    function contextDigest() external view returns (bytes32);
    function choiceWindow() external view returns (uint256);
    function stageTicket() external view returns (bytes32);
    function armedDigest() external view returns (bytes32);
    function lastTraceHash() external view returns (bytes32);
}

interface IWraithGate {
    function surveyFailed() external view returns (bool);
    function bound() external view returns (bool);
    function constructorPassed() external view returns (bool);
    function windowSealed() external view returns (bool);
    function openDigest() external view returns (bytes32);
    function windowDigest() external view returns (bytes32);
    function windowMarker() external view returns (bytes32);
    function stagedCursor() external view returns (bytes32);
    function courier() external view returns (address);
    function entrySize() external view returns (uint256);
}
