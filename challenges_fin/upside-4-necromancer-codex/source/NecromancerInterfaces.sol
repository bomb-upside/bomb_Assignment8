// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface INecromancerVault {
    function observed() external view returns (bool);
    function observationDigest() external view returns (bytes32);
    function rootObserved() external view returns (bool);
    function ledgerObserved() external view returns (bool);
    function lastOrigin() external view returns (address);
}

interface INecromancerPacked {
    function pivotCommitted() external view returns (bool);
    function targetCommitted() external view returns (bool);
    function targetReached() external view returns (bool);
    function targetDigest() external view returns (bytes32);
    function packedBoundaryDigest() external view returns (bytes32);
}

interface INecromancerArchive {
    function surveySealed() external view returns (bool);
    function archived() external view returns (bool);
    function rehydrated() external view returns (bool);
    function synchronized() external view returns (bool);
    function orphanKey() external view returns (uint256);
    function orphanPayload() external view returns (uint256);
    function nodeMarker() external view returns (uint256);
    function rehydrateDigest() external view returns (bytes32);
    function syncDigest() external view returns (bytes32);
}

interface INecromancerDesk {
    function reviewed() external view returns (bool);
    function bridgeReady() external view returns (bool);
    function laneCommitted() external view returns (bool);
    function settled() external view returns (bool);
    function bridgeActor() external view returns (address);
    function displayOperator() external view returns (address);
    function lastOrigin() external view returns (address);
    function closureNote(address expectedOrigin) external view returns (bytes32);
}

interface INecromancerBundle {
    function seed() external view returns (bytes32);
    function vault() external view returns (address);
    function packed() external view returns (address);
    function archive() external view returns (address);
    function desk() external view returns (address);
    function routeAnchor(address expectedOrigin) external view returns (bytes32);
}
