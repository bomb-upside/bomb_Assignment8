// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

contract AfterimageOracleBounded {
    error ControllerOnly();
    error BadCaller();

    address public immutable controller;
    mapping(address => bool) public boundLab;

    constructor() {
        controller = msg.sender;
    }

    function bindLab(address lab) external {
        if (msg.sender != controller) revert ControllerOnly();
        boundLab[lab] = true;
    }

    function blobWords(uint256 words, bytes32 salt) external view returns (bytes memory) {
        if (!boundLab[msg.sender]) revert BadCaller();
        return _buildBlob(words, salt);
    }

    function _buildBlob(uint256 words, bytes32 salt) internal pure returns (bytes memory out) {
        out = new bytes(words * 32);
        for (uint256 i = 0; i < words; i++) {
            bytes32 chunk = keccak256(abi.encodePacked(salt, i));
            assembly {
                mstore(add(add(out, 0x20), mul(i, 0x20)), chunk)
            }
        }
    }
}

contract AfterimageOracleOversize {
    error ControllerOnly();
    error BadCaller();

    address public immutable controller;
    mapping(address => bool) public boundLab;

    constructor() {
        controller = msg.sender;
    }

    function bindLab(address lab) external {
        if (msg.sender != controller) revert ControllerOnly();
        boundLab[lab] = true;
    }

    function blobWords(uint256 words, bytes32 salt) external view returns (bytes memory) {
        if (!boundLab[msg.sender]) revert BadCaller();
        return _buildBlob(words, salt);
    }

    function fingerprint(uint256 words, bytes32 salt) external view returns (bytes32) {
        if (!boundLab[msg.sender]) revert BadCaller();
        return keccak256(abi.encodePacked("AFTER_OVERSIZE_FP", words, salt));
    }

    function _buildBlob(uint256 words, bytes32 salt) internal pure returns (bytes memory out) {
        out = new bytes(words * 32);
        for (uint256 i = 0; i < words; i++) {
            bytes32 chunk = keccak256(abi.encodePacked(salt, i));
            assembly {
                mstore(add(add(out, 0x20), mul(i, 0x20)), chunk)
            }
        }
    }
}

