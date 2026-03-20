// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {CinderRoute} from "./CinderRoute.sol";
import {ICinderProgram, ICinderReservation} from "./CinderInterfaces.sol";

contract CinderEnvelope is CinderRoute {
    error InvalidState();
    error BadTicket();
    error DeployFailed();
    error PeersAlreadyBound();

    bytes32 public immutable seed;
    bytes32 public immutable primarySigil;
    bytes32 public immutable secondarySigil;
    uint256 public immutable maxArtifactSize;

    address public programModule;
    address public reservationModule;

    uint256 public nonce;
    bytes32 public surveyNote;
    bytes32 public stateAnchor;
    bytes32 public stagedCreationHash;
    address public deployedArtifact;
    bytes32 public artifactCodehash;
    bool public sizedOk;
    bytes32 public reviewAnchor;
    bytes32 public primaryEcho;
    bytes32 public mirrorEcho;
    bytes32 public joinedEcho;
    bool public settled;

    constructor(address learner_, bytes32 seed_) CinderRoute(learner_) {
        seed = seed_;
        primarySigil = keccak256(abi.encodePacked(seed_, "CINDER_ENV_A"));
        secondarySigil = keccak256(abi.encodePacked(seed_, "CINDER_ENV_B"));
        maxArtifactSize = 1024;
    }

    function bindPeers(address program_, address reservation_) external {
        if (programModule != address(0) || reservationModule != address(0)) revert PeersAlreadyBound();
        programModule = program_;
        reservationModule = reservation_;
    }

    function surveyArtifact(bytes32 binder) external learnerOriginOnly returns (bytes32 digest) {
        _bindOperator();
        if (surveyNote != bytes32(0)) revert InvalidState();

        digest = keccak256(abi.encodePacked(seed, learner, operator, address(this), binder, "CINDER_ENV_SURVEY"));
        surveyNote = digest;
        stateAnchor = keccak256(abi.encodePacked(digest, address(this), uint256(0x11)));
    }

    function stageCreation(bytes32 creationHash, bytes32 memo, bytes32 ticket) external learnerOriginOnly {
        _bindOperator();
        if (surveyNote == bytes32(0) || stagedCreationHash != bytes32(0) || deployedArtifact != address(0)) revert InvalidState();
        if (ICinderProgram(programModule).surveyNote() == bytes32(0)) revert InvalidState();

        bytes32 expectedMemo =
            keccak256(abi.encodePacked(surveyNote, ICinderProgram(programModule).surveyNote(), creationHash, operator, "CINDER_ENV_STAGE"));
        if (memo != expectedMemo) revert InvalidState();

        uint256 nextNonce = nonce + 1;
        bytes32 expectedTicket = keccak256(
            abi.encodePacked(seed, learner, operator, surveyNote, creationHash, memo, nextNonce, "CINDER_ENV_STAGE")
        );
        if (ticket != expectedTicket) revert BadTicket();

        stagedCreationHash = creationHash;
        nonce = nextNonce;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, creationHash, memo, ticket, nextNonce));
    }

    function deployArtifact(bytes memory creationCode, bytes32 receipt) external learnerOriginOnly returns (address deployed) {
        _bindOperator();
        if (surveyNote == bytes32(0) || stagedCreationHash == bytes32(0) || deployedArtifact != address(0)) revert InvalidState();
        if (keccak256(creationCode) != stagedCreationHash) revert InvalidState();

        bytes32 expectedReceipt =
            keccak256(abi.encodePacked(stateAnchor, stagedCreationHash, operator, address(this), "CINDER_ENV_DEPLOY"));
        if (receipt != expectedReceipt) revert BadTicket();

        deployed = _create(creationCode);
        if (deployed == address(0)) revert DeployFailed();

        deployedArtifact = deployed;
        artifactCodehash = deployed.codehash;
        uint256 size = deployed.code.length;
        sizedOk = size > 0 && size <= maxArtifactSize;
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, receipt, deployed, artifactCodehash, nonce));
    }

    function armReview(bytes32 memo, bytes32 ticket) external learnerOriginOnly {
        _bindOperator();
        if (deployedArtifact == address(0) || reviewAnchor != bytes32(0)) revert InvalidState();
        if (ICinderReservation(reservationModule).predictionAnchor() == bytes32(0)) revert InvalidState();

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                surveyNote, deployedArtifact, artifactCodehash, ICinderReservation(reservationModule).predictionAnchor(), "CINDER_ENV_REVIEW"
            )
        );
        if (memo != expectedMemo) revert InvalidState();

        uint256 nextNonce = nonce + 1;
        bytes32 expectedTicket = keccak256(
            abi.encodePacked(seed, learner, operator, deployedArtifact, surveyNote, memo, nextNonce, "CINDER_ENV_REVIEW")
        );
        if (ticket != expectedTicket) revert BadTicket();

        reviewAnchor = keccak256(abi.encodePacked(stateAnchor, memo, ticket, nextNonce, deployedArtifact, artifactCodehash));
        nonce = nextNonce;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, reviewAnchor, nonce));
    }

    function samplePrimary(bytes32 receipt) external learnerOriginOnly {
        _bindOperator();
        if (reviewAnchor == bytes32(0) || primaryEcho != bytes32(0)) revert InvalidState();

        bytes32 expectedReceipt =
            keccak256(abi.encodePacked(reviewAnchor, primarySigil, operator, address(this), "CINDER_ENV_PRIMARY"));
        if (receipt != expectedReceipt) revert BadTicket();

        bytes32 observed = _probe(primarySigil);
        bytes32 expected = keccak256(abi.encodePacked(primarySigil, surveyNote, bytes1(0x11)));
        if (observed != expected) revert InvalidState();

        primaryEcho = observed;
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, observed, receipt, nonce));
    }

    function sampleMirror(bytes32 receipt) external learnerOriginOnly {
        _bindOperator();
        if (reviewAnchor == bytes32(0) || primaryEcho == bytes32(0) || mirrorEcho != bytes32(0)) revert InvalidState();

        bytes32 expectedReceipt =
            keccak256(abi.encodePacked(reviewAnchor, secondarySigil, operator, address(this), "CINDER_ENV_MIRROR"));
        if (receipt != expectedReceipt) revert BadTicket();

        bytes32 observed = _probe(secondarySigil);
        bytes32 expected = keccak256(abi.encodePacked(secondarySigil, surveyNote, bytes1(0x22)));
        if (observed != expected || observed == primaryEcho) revert InvalidState();

        mirrorEcho = observed;
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, observed, receipt, nonce));
    }

    function consolidateEnvelope(bytes32 receipt) external learnerOriginOnly {
        _bindOperator();
        if (reviewAnchor == bytes32(0) || primaryEcho == bytes32(0) || mirrorEcho == bytes32(0) || settled) revert InvalidState();
        if (ICinderProgram(programModule).observeAnchor() == bytes32(0)) revert InvalidState();
        if (ICinderReservation(reservationModule).reviewAnchor() == bytes32(0)) revert InvalidState();

        bytes32 expectedReceipt = keccak256(
            abi.encodePacked(
                reviewAnchor,
                ICinderProgram(programModule).observeAnchor(),
                ICinderReservation(reservationModule).reviewAnchor(),
                operator,
                address(this),
                "CINDER_ENV_JOIN"
            )
        );
        if (receipt != expectedReceipt) revert BadTicket();

        bytes32 joinedSigil = bytes32(uint256(primarySigil) ^ uint256(secondarySigil));
        bytes32 observed = _probe(joinedSigil);
        bytes32 expected = keccak256(abi.encodePacked(joinedSigil, surveyNote, bytes1(0x33)));
        if (observed != expected || observed == primaryEcho || observed == mirrorEcho) revert InvalidState();

        joinedEcho = observed;
        settled = true;
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, observed, receipt, nonce));
    }

    function _create(bytes memory creationCode) private returns (address deployed) {
        assembly {
            deployed := create(0, add(creationCode, 0x20), mload(creationCode))
        }
    }

    function _probe(bytes32 probeWord) private view returns (bytes32 result) {
        (bool ok, bytes memory ret) = deployedArtifact.staticcall(abi.encode(probeWord));
        if (!ok || ret.length < 32) revert InvalidState();
        result = abi.decode(ret, (bytes32));
    }
}
