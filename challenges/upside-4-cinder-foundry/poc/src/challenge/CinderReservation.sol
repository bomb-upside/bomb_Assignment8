// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {CinderRoute} from "./CinderRoute.sol";
import {ICinderEnvelope, ICinderProgram} from "./CinderInterfaces.sol";

contract CinderReservation is CinderRoute {
    error InvalidState();
    error BadTicket();
    error DeployFailed();
    error SaltAlreadyUsed(bytes32 salt);
    error PeersAlreadyBound();

    bytes32 public immutable seed;
    bytes32 public immutable primaryProbe;
    bytes32 public immutable secondaryProbe;

    address public envelopeModule;
    address public programModule;

    uint256 public nonce;
    bytes32 public surveyNote;
    bytes32 public stateAnchor;
    bytes32 public stagedInitHash;
    bytes32 public stagedSalt;
    address public stagedPredicted;
    bytes32 public predictionAnchor;
    address public deployedRuntime;
    bytes32 public deployedSalt;
    bool public create2Matched;
    bytes32 public reviewAnchor;
    bytes32 public primaryEcho;
    bytes32 public mirrorEcho;
    bytes32 public joinedEcho;
    bool public runtimeCheckOk;
    bool public settled;

    mapping(bytes32 => bool) public usedSalt;

    constructor(address learner_, bytes32 seed_) CinderRoute(learner_) {
        seed = seed_;
        primaryProbe = keccak256(abi.encodePacked(seed_, "CINDER_RES_A"));
        secondaryProbe = keccak256(abi.encodePacked(seed_, "CINDER_RES_B"));
    }

    function bindPeers(address envelope_, address program_) external {
        if (envelopeModule != address(0) || programModule != address(0)) revert PeersAlreadyBound();
        envelopeModule = envelope_;
        programModule = program_;
    }

    function surveyManifest(bytes32 binder) external learnerOriginOnly returns (bytes32 digest) {
        _bindOperator();
        if (surveyNote != bytes32(0)) revert InvalidState();

        digest = keccak256(abi.encodePacked(seed, learner, operator, address(this), binder, "CINDER_RES_SURVEY"));
        surveyNote = digest;
        stateAnchor = keccak256(abi.encodePacked(digest, address(this), uint256(0x31)));
    }

    function stageReservation(
        bytes32 userSalt,
        address predictedAddress,
        bytes32 initHash,
        bytes32 memo,
        bytes32 ticket
    ) external learnerOriginOnly {
        _bindOperator();
        if (surveyNote == bytes32(0) || stagedInitHash != bytes32(0) || deployedRuntime != address(0) || usedSalt[userSalt]) {
            revert InvalidState();
        }
        if (ICinderEnvelope(envelopeModule).surveyNote() == bytes32(0)) revert InvalidState();

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                surveyNote, ICinderEnvelope(envelopeModule).surveyNote(), userSalt, predictedAddress, initHash, operator, "CINDER_RES_STAGE"
            )
        );
        if (memo != expectedMemo) revert InvalidState();

        uint256 nextNonce = nonce + 1;
        bytes32 expectedTicket = keccak256(
            abi.encodePacked(
                seed, learner, operator, surveyNote, userSalt, predictedAddress, initHash, memo, nextNonce, "CINDER_RES_STAGE"
            )
        );
        if (ticket != expectedTicket) revert BadTicket();

        stagedInitHash = initHash;
        stagedSalt = userSalt;
        stagedPredicted = predictedAddress;
        nonce = nextNonce;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, userSalt, predictedAddress, initHash, memo, ticket, nextNonce));
    }

    function confirmPrediction(bytes32 receipt) external learnerOriginOnly {
        _bindOperator();
        if (surveyNote == bytes32(0) || stagedInitHash == bytes32(0) || predictionAnchor != bytes32(0)) revert InvalidState();

        bytes32 expectedReceipt = keccak256(abi.encodePacked(stateAnchor, stagedSalt, stagedPredicted, operator, "CINDER_RES_PREDICT"));
        if (receipt != expectedReceipt) revert BadTicket();

        address expectedAddress = _computeCreate2Address(address(this), stagedSalt, stagedInitHash);
        if (expectedAddress != stagedPredicted) revert InvalidState();

        predictionAnchor = keccak256(abi.encodePacked(stateAnchor, stagedSalt, stagedPredicted, receipt));
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, predictionAnchor, nonce));
    }

    function deployReserved(bytes memory creationCode, bytes32 receipt) external learnerOriginOnly returns (address deployed) {
        _bindOperator();
        if (surveyNote == bytes32(0) || predictionAnchor == bytes32(0) || deployedRuntime != address(0)) revert InvalidState();
        if (keccak256(creationCode) != stagedInitHash) revert InvalidState();
        if (usedSalt[stagedSalt]) revert SaltAlreadyUsed(stagedSalt);

        bytes32 expectedReceipt =
            keccak256(abi.encodePacked(predictionAnchor, stagedInitHash, operator, address(this), "CINDER_RES_DEPLOY"));
        if (receipt != expectedReceipt) revert BadTicket();

        usedSalt[stagedSalt] = true;
        deployed = _create2(creationCode, stagedSalt);
        if (deployed == address(0) || deployed != stagedPredicted) revert DeployFailed();

        deployedRuntime = deployed;
        deployedSalt = stagedSalt;
        create2Matched = true;
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, receipt, deployed, deployedSalt, nonce));
    }

    function reviewPrimary(bytes32 receipt) external learnerOriginOnly {
        _bindOperator();
        if (deployedRuntime == address(0) || !create2Matched || reviewAnchor != bytes32(0)) revert InvalidState();
        if (ICinderProgram(programModule).deployedRuntime() == address(0)) revert InvalidState();

        bytes32 expectedReceipt = keccak256(
            abi.encodePacked(
                stateAnchor, deployedRuntime, ICinderProgram(programModule).deployedRuntime(), operator, address(this), "CINDER_RES_REVIEW_A"
            )
        );
        if (receipt != expectedReceipt) revert BadTicket();

        bytes32 observed = _probe(primaryProbe);
        bytes32 expected = keccak256(abi.encodePacked(primaryProbe, surveyNote, deployedRuntime, bytes1(0x11)));
        if (observed != expected) revert InvalidState();

        primaryEcho = observed;
        reviewAnchor = keccak256(abi.encodePacked(stateAnchor, observed, receipt, nonce + 1));
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, reviewAnchor, nonce));
    }

    function reviewMirror(bytes32 receipt) external learnerOriginOnly {
        _bindOperator();
        if (reviewAnchor == bytes32(0) || primaryEcho == bytes32(0) || mirrorEcho != bytes32(0)) revert InvalidState();

        bytes32 expectedReceipt =
            keccak256(abi.encodePacked(reviewAnchor, secondaryProbe, operator, address(this), "CINDER_RES_REVIEW_B"));
        if (receipt != expectedReceipt) revert BadTicket();

        bytes32 observed = _probe(secondaryProbe);
        bytes32 expected = keccak256(abi.encodePacked(secondaryProbe, surveyNote, deployedRuntime, bytes1(0x22)));
        if (observed != expected || observed == primaryEcho) revert InvalidState();

        mirrorEcho = observed;
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, observed, receipt, nonce));
    }

    function finalizeReservation(bytes32 receipt) external learnerOriginOnly {
        _bindOperator();
        if (reviewAnchor == bytes32(0) || mirrorEcho == bytes32(0) || settled) revert InvalidState();
        if (ICinderEnvelope(envelopeModule).reviewAnchor() == bytes32(0)) revert InvalidState();
        if (ICinderProgram(programModule).observeAnchor() == bytes32(0)) revert InvalidState();

        bytes32 expectedReceipt = keccak256(
            abi.encodePacked(
                reviewAnchor,
                ICinderEnvelope(envelopeModule).reviewAnchor(),
                ICinderProgram(programModule).observeAnchor(),
                operator,
                address(this),
                "CINDER_RES_FINAL"
            )
        );
        if (receipt != expectedReceipt) revert BadTicket();

        bytes32 joinedProbe = bytes32(uint256(primaryProbe) ^ uint256(secondaryProbe));
        bytes32 observed = _probe(joinedProbe);
        bytes32 expected = keccak256(abi.encodePacked(joinedProbe, surveyNote, deployedRuntime, bytes1(0x33)));
        if (observed != expected || observed == mirrorEcho) revert InvalidState();

        joinedEcho = observed;
        runtimeCheckOk = true;
        settled = true;
        nonce += 1;
        stateAnchor = keccak256(abi.encodePacked(stateAnchor, observed, receipt, nonce));
    }

    function _computeCreate2Address(address deployer, bytes32 userSalt, bytes32 initCodeHash) internal pure returns (address) {
        bytes32 digest = keccak256(abi.encodePacked(bytes1(0xff), deployer, userSalt, initCodeHash));
        return address(uint160(uint256(digest)));
    }

    function _create2(bytes memory creationCode, bytes32 userSalt) private returns (address deployed) {
        assembly {
            deployed := create2(0, add(creationCode, 0x20), mload(creationCode), userSalt)
        }
    }

    function _probe(bytes32 probeWord) private view returns (bytes32 result) {
        (bool ok, bytes memory ret) = deployedRuntime.staticcall(abi.encode(probeWord));
        if (!ok || ret.length < 32) revert InvalidState();
        result = abi.decode(ret, (bytes32));
    }
}
