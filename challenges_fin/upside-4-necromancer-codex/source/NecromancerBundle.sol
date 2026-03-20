// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {
    INecromancerVault,
    INecromancerPacked,
    INecromancerArchive,
    INecromancerDesk
} from "./NecromancerInterfaces.sol";

contract NecromancerBundle {
    address public immutable learner;
    bytes32 public immutable seed;
    address public immutable vault;
    address public immutable packed;
    address public immutable archive;
    address public immutable desk;

    constructor(address learner_, bytes32 seed_, address vault_, address packed_, address archive_, address desk_) {
        learner = learner_;
        seed = seed_;
        vault = vault_;
        packed = packed_;
        archive = archive_;
        desk = desk_;
    }

    function components() external view returns (address, address, address, address) {
        return (vault, packed, archive, desk);
    }

    function routeAnchor(address expectedOrigin) external view returns (bytes32) {
        bytes32 vaultTrace = _vaultTrace();
        if (vaultTrace == bytes32(0)) return bytes32(0);

        bytes32 packedTrace = _packedTrace();
        if (packedTrace == bytes32(0)) return bytes32(0);

        bytes32 archiveTrace = _archiveTrace();
        if (archiveTrace == bytes32(0)) return bytes32(0);

        bytes32 deskTrace = INecromancerDesk(desk).closureNote(expectedOrigin);
        if (deskTrace == bytes32(0)) return bytes32(0);

        return keccak256(abi.encodePacked(vaultTrace, packedTrace, archiveTrace, deskTrace, learner, seed, uint256(0x11)));
    }

    function _vaultTrace() internal view returns (bytes32) {
        INecromancerVault vault_ = INecromancerVault(vault);
        if (!vault_.rootObserved()) return bytes32(0);
        if (!vault_.ledgerObserved()) return bytes32(0);
        if (!vault_.observed()) return bytes32(0);
        return keccak256(abi.encodePacked(vault_.observationDigest(), vault_.lastOrigin(), uint256(0x21)));
    }

    function _packedTrace() internal view returns (bytes32) {
        INecromancerPacked packed_ = INecromancerPacked(packed);
        if (!packed_.pivotCommitted()) return bytes32(0);
        if (!packed_.targetCommitted()) return bytes32(0);
        if (!packed_.targetReached()) return bytes32(0);
        return keccak256(abi.encodePacked(packed_.targetDigest(), packed_.packedBoundaryDigest(), uint256(0x31)));
    }

    function _archiveTrace() internal view returns (bytes32) {
        INecromancerArchive archive_ = INecromancerArchive(archive);
        if (!archive_.surveySealed()) return bytes32(0);
        if (!archive_.archived()) return bytes32(0);
        if (!archive_.rehydrated()) return bytes32(0);
        if (!archive_.synchronized()) return bytes32(0);
        return keccak256(
            abi.encodePacked(
                archive_.rehydrateDigest(),
                archive_.syncDigest(),
                archive_.orphanKey(),
                archive_.orphanPayload(),
                archive_.nodeMarker(),
                uint256(0x41)
            )
        );
    }
}
