// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IDirgeArithmetic {
    function learner() external view returns (address);
    function choir() external view returns (address);
    function conductor() external view returns (address);
    function emberLatch() external view returns (bytes32);
    function ashLatch() external view returns (bytes32);
    function choirNote() external view returns (bytes32);
    function hushLatch() external view returns (bytes32);
    function ashCrest() external view returns (bytes32);
    function checkedCallCount() external view returns (uint256);
    function uncheckedCallCount() external view returns (uint256);
    function ashTurns() external view returns (uint256);
    function ashUsed() external view returns (bool);
    function ashCrestRaised() external view returns (bool);
    function emberCrowned() external view returns (bool);
    function emberLoad() external view returns (uint256);
}

interface IDirgeRevert {
    function learner() external view returns (address);
    function meter() external view returns (address);
    function oracle() external view returns (address);
    function conductor() external view returns (address);
    function brassCode() external view returns (uint256);
    function heardBrass() external view returns (bool);
    function heardVelvet() external view returns (bool);
    function brassExact() external view returns (bool);
    function rawChorus() external view returns (bool);
    function typedChorus() external view returns (bool);
    function velvetPair() external view returns (bool);
    function versePair() external view returns (bool);
    function hushed() external view returns (bool);
    function brassNote() external view returns (bytes32);
    function velvetNote() external view returns (bytes32);
    function chorusNote() external view returns (bytes32);
    function scoreNote() external view returns (bytes32);
    function hushNote() external view returns (bytes32);
    function codaNote() external view returns (bytes32);
    function lastOracle() external view returns (address);
}

interface IDirgeProbe {
    function triggerPanic(uint256 value) external returns (uint256);
    function triggerCustom() external;
}
