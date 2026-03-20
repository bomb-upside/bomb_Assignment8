// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {CinderRoute} from "./CinderRoute.sol";
import {ICinderEnvelope, ICinderReservation} from "./CinderInterfaces.sol";

contract CinderProgram is CinderRoute {
    error InvalidState();
    error BadTicket();
    error DeployFailed();
    error ForbiddenOpcode(uint8 opcode);
    error PeersAlreadyBound();

    bytes32 public immutable seed;
    bytes32 public immutable anchorA;
    bytes32 public immutable anchorB;
    uint256 public immutable maxRuntimeSize;

    address public envelopeModule;
    address public reservationModule;

    uint256 public nonce;
    bytes32 public surveyNote;
    bytes32 public stateAnchor;
    bytes32 public stagedRuntimeHash;
    address public deployedRuntime;
    bytes32 public runtimeCodehash;
    bool public runtimeWhitelistOk;
    bytes32 public observeAnchor;
    bytes32 public observedMask;
    bytes32 public mirrorEcho;
    bytes32 public joinedEcho;
    bool public programProbeOk;
    bool public settled;

    constructor(address learner_, bytes32 seed_) CinderRoute(learner_) {
        seed = seed_;
        anchorA = keccak256(abi.encodePacked(seed_, "CINDER_PROG_A"));
        anchorB = keccak256(abi.encodePacked(seed_, "CINDER_PROG_B"));
        maxRuntimeSize = 96;
    }

    function bindPeers(address envelope_, address reservation_) external {
        if (envelopeModule != address(0) || reservationModule != address(0)) revert PeersAlreadyBound();
        envelopeModule = envelope_;
        reservationModule = reservation_;
    }

    function surveyProgram(bytes32 binder) external learnerOriginOnly returns (bytes32 digest) {
        _bindOperator();
        if (surveyNote != bytes32(0)) revert InvalidState();

        digest = keccak256(abi.encodePacked(seed, learner, operator, address(this), binder, "CINDER_PROG_SURVEY"));
        surveyNote = digest;
        stateAnchor = keccak256(abi.encodePacked(digest, address(this), uint256(0x21)));
    }

    function stageRuntime(bytes32 runtimeHash, bytes32 memo, bytes32 ticket) external learnerOriginOnly {
        _bindOperator();
        if (surveyNote == bytes32(0) || stagedRuntimeHash != bytes32(0) || deployedRuntime != address(0)) revert InvalidState();
        if (ICinderReservation(reservationModule).surveyNote() == bytes32(0)) revert InvalidState();

        bytes32 expectedMemo =
            keccak256(abi.encodePacked(surveyNote, ICinderReservation(reservationModule).surveyNote(), runtimeHash, operator, "CINDER_PROG_STAGE"));
        if (memo != expectedMemo) revert InvalidState();

        uint256 nextNonce = nonce + 1;
        bytes32 expectedTicket = keccak256(
            abi.encodePacked(address(this), learner, operator, surveyNote, runtimeHash, memo, nextNonce, "CINDER_PROG_STAGE")
        );
        if (ticket != expectedTicket) revert BadTicket();

        stagedRuntimeHash = runtimeHash;
        nonce = nextNonce;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, runtimeHash, memo, ticket, nextNonce));
    }

    function deployRuntime(bytes memory runtimeCode, bytes32 receipt) external learnerOriginOnly returns (address deployed) {
        _bindOperator();
        if (surveyNote == bytes32(0) || stagedRuntimeHash == bytes32(0) || deployedRuntime != address(0)) revert InvalidState();
        if (keccak256(runtimeCode) != stagedRuntimeHash) revert InvalidState();
        if (runtimeCode.length == 0 || runtimeCode.length > maxRuntimeSize) revert InvalidState();

        bytes32 expectedReceipt =
            keccak256(abi.encodePacked(stateAnchor, stagedRuntimeHash, operator, address(this), "CINDER_PROG_DEPLOY"));
        if (receipt != expectedReceipt) revert BadTicket();

        _scanRuntimeShape(runtimeCode);

        bytes memory creationCode = _buildCreationCode(runtimeCode);
        deployed = _create(creationCode);
        if (deployed == address(0)) revert DeployFailed();

        deployedRuntime = deployed;
        runtimeCodehash = deployed.codehash;
        runtimeWhitelistOk = true;
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, receipt, deployed, runtimeCodehash, nonce));
    }

    function openObservation(bytes32 memo, bytes32 ticket) external learnerOriginOnly {
        _bindOperator();
        if (deployedRuntime == address(0) || observeAnchor != bytes32(0)) revert InvalidState();
        if (ICinderEnvelope(envelopeModule).deployedArtifact() == address(0)) revert InvalidState();

        bytes32 expectedMemo =
            keccak256(abi.encodePacked(surveyNote, runtimeCodehash, ICinderEnvelope(envelopeModule).deployedArtifact(), "CINDER_PROG_OBSERVE"));
        if (memo != expectedMemo) revert InvalidState();

        uint256 nextNonce = nonce + 1;
        bytes32 expectedTicket = keccak256(
            abi.encodePacked(address(this), learner, operator, deployedRuntime, memo, nextNonce, "CINDER_PROG_OBSERVE")
        );
        if (ticket != expectedTicket) revert BadTicket();

        bytes32 first = _probe(anchorA);
        bytes32 expectedFirst = bytes32(uint256(anchorA) ^ uint256(surveyNote));
        if (first != expectedFirst) revert InvalidState();

        observedMask = bytes32(uint256(first) ^ uint256(anchorA));
        if (observedMask != surveyNote) revert InvalidState();

        observeAnchor = keccak256(abi.encodePacked(stateAnchor, first, memo, ticket, nextNonce));
        nonce = nextNonce;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, observeAnchor, nonce));
    }

    function captureMirror(bytes32 receipt) external learnerOriginOnly {
        _bindOperator();
        if (observeAnchor == bytes32(0) || observedMask == bytes32(0) || mirrorEcho != bytes32(0)) revert InvalidState();

        bytes32 expectedReceipt =
            keccak256(abi.encodePacked(observeAnchor, observedMask, operator, address(this), "CINDER_PROG_MIRROR"));
        if (receipt != expectedReceipt) revert BadTicket();

        bytes32 observed = _probe(anchorB);
        bytes32 expected = bytes32(uint256(anchorB) ^ uint256(observedMask));
        if (observed != expected) revert InvalidState();

        mirrorEcho = observed;
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, observed, receipt, nonce));
    }

    function finalizeProgram(bytes32 receipt) external learnerOriginOnly {
        _bindOperator();
        if (observeAnchor == bytes32(0) || mirrorEcho == bytes32(0) || settled) revert InvalidState();
        if (ICinderEnvelope(envelopeModule).reviewAnchor() == bytes32(0)) revert InvalidState();
        if (ICinderReservation(reservationModule).predictionAnchor() == bytes32(0)) revert InvalidState();

        bytes32 expectedReceipt = keccak256(
            abi.encodePacked(
                observeAnchor,
                ICinderEnvelope(envelopeModule).reviewAnchor(),
                ICinderReservation(reservationModule).predictionAnchor(),
                operator,
                address(this),
                "CINDER_PROG_FINAL"
            )
        );
        if (receipt != expectedReceipt) revert BadTicket();

        bytes32 joinedAnchor = bytes32(uint256(anchorA) ^ uint256(anchorB));
        bytes32 observed = _probe(joinedAnchor);
        bytes32 expected = bytes32(uint256(joinedAnchor) ^ uint256(observedMask));
        if (observed != expected || observed == mirrorEcho) revert InvalidState();

        joinedEcho = observed;
        programProbeOk = true;
        settled = true;
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, observed, receipt, nonce));
    }

    function _scanRuntimeShape(bytes memory runtimeCode) private pure {
        uint256 i = 0;
        while (i < runtimeCode.length) {
            uint8 op = uint8(runtimeCode[i]);
            if (op >= 0x60 && op <= 0x7F) {
                uint256 pushBytes = uint256(op) - 0x5F;
                if (i + pushBytes >= runtimeCode.length) revert InvalidState();
                i += pushBytes + 1;
                continue;
            }

            if (!_isWhitelistedOpcode(op)) revert ForbiddenOpcode(op);
            unchecked {
                i += 1;
            }
        }
    }

    function _isWhitelistedOpcode(uint8 op) private pure returns (bool) {
        if (op == 0x00 || op == 0x56 || op == 0x57 || op == 0x5B) return true;
        if (op == 0x5F) return true;
        if (op == 0x35 || op == 0x36 || op == 0x37 || op == 0x50 || op == 0x51 || op == 0x52 || op == 0x53) {
            return true;
        }
        if (op >= 0x01 && op <= 0x1D) return true;
        if (op == 0x20) return true;
        if (op >= 0x80 && op <= 0x8F) return true;
        if (op >= 0x90 && op <= 0x9F) return true;
        if (op == 0xF3 || op == 0xFD) return true;
        return false;
    }

    function _buildCreationCode(bytes memory runtimeCode) private pure returns (bytes memory creationCode) {
        uint256 len = runtimeCode.length;
        if (len > type(uint8).max) revert InvalidState();

        creationCode = abi.encodePacked(
            hex"60",
            bytes1(uint8(len)),
            hex"600c60003960",
            bytes1(uint8(len)),
            hex"6000f3",
            runtimeCode
        );
    }

    function _create(bytes memory creationCode) private returns (address deployed) {
        assembly {
            deployed := create(0, add(creationCode, 0x20), mload(creationCode))
        }
    }

    function _probe(bytes32 probeWord) private view returns (bytes32 result) {
        (bool ok, bytes memory ret) = deployedRuntime.staticcall(abi.encode(probeWord));
        if (!ok || ret.length < 32) revert InvalidState();
        result = abi.decode(ret, (bytes32));
    }
}
