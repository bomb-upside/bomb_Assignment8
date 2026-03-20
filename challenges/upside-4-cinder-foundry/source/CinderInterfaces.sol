// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface ICinderEnvelope {
    function learner() external view returns (address);
    function operator() external view returns (address);
    function programModule() external view returns (address);
    function reservationModule() external view returns (address);
    function surveyNote() external view returns (bytes32);
    function stateAnchor() external view returns (bytes32);
    function deployedArtifact() external view returns (address);
    function artifactCodehash() external view returns (bytes32);
    function sizedOk() external view returns (bool);
    function reviewAnchor() external view returns (bytes32);
    function primaryEcho() external view returns (bytes32);
    function mirrorEcho() external view returns (bytes32);
    function joinedEcho() external view returns (bytes32);
    function settled() external view returns (bool);
    function primarySigil() external view returns (bytes32);
    function secondarySigil() external view returns (bytes32);
}

interface ICinderProgram {
    function learner() external view returns (address);
    function operator() external view returns (address);
    function envelopeModule() external view returns (address);
    function reservationModule() external view returns (address);
    function surveyNote() external view returns (bytes32);
    function stateAnchor() external view returns (bytes32);
    function deployedRuntime() external view returns (address);
    function runtimeCodehash() external view returns (bytes32);
    function runtimeWhitelistOk() external view returns (bool);
    function observeAnchor() external view returns (bytes32);
    function observedMask() external view returns (bytes32);
    function mirrorEcho() external view returns (bytes32);
    function joinedEcho() external view returns (bytes32);
    function programProbeOk() external view returns (bool);
    function settled() external view returns (bool);
    function anchorA() external view returns (bytes32);
    function anchorB() external view returns (bytes32);
}

interface ICinderReservation {
    function learner() external view returns (address);
    function operator() external view returns (address);
    function envelopeModule() external view returns (address);
    function programModule() external view returns (address);
    function surveyNote() external view returns (bytes32);
    function stateAnchor() external view returns (bytes32);
    function stagedPredicted() external view returns (address);
    function stagedSalt() external view returns (bytes32);
    function predictionAnchor() external view returns (bytes32);
    function deployedRuntime() external view returns (address);
    function deployedSalt() external view returns (bytes32);
    function create2Matched() external view returns (bool);
    function reviewAnchor() external view returns (bytes32);
    function mirrorEcho() external view returns (bytes32);
    function joinedEcho() external view returns (bytes32);
    function runtimeCheckOk() external view returns (bool);
    function settled() external view returns (bool);
    function primaryProbe() external view returns (bytes32);
    function secondaryProbe() external view returns (bytes32);
}
