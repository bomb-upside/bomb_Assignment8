// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IWraithKernel, IWraithSurvey} from "./WraithInterfaces.sol";

abstract contract WraithContextStorage {
    bool public initialized;
    address public implementation;
    address public owner;
    address public kernel;
    address public survey;
    address public contextSelf;
    uint256 public targetValue;
    uint256 public value;
    address public seenSender;
    address public seenOrigin;
    uint256 public writeNonce;
    bytes32 public lastTraceHash;
    bytes32 public contextDigest;
    bool public usedDirectPath;
    bool public usedDelegatePath;
    bool public stageBound;
    bool public armedReady;
    bytes32 public armedDigest;
    bytes32 public stageTicket;
    address public stagedSender;
    uint256 public choiceWindow;
}

contract WraithContextLogic is WraithContextStorage {
    error AlreadyInitialized();
    error LearnerOriginOnly(address expected, address actual);
    error Accessgrant();
    error StageRequired();
    error StageActorMismatch(address expected, address actual);
    error BadChoice(uint256 expected, uint256 actual);
    error BadMemo();

    function initialize(
        address learner_,
        address kernel_,
        address survey_,
        uint256 targetValue_
    ) external {
        if (initialized) revert AlreadyInitialized();
        initialized = true;
        implementation = address(this);
        owner = learner_;
        kernel = kernel_;
        survey = survey_;
        contextSelf = address(this);
        targetValue = targetValue_;
    }

    function stageContext(bytes32 salt) external {
        _requireRoute();
        if (!IWraithKernel(kernel).delegateSeen()) revert StageRequired();

        bool viaDelegate = address(this) != contextSelf;
        armedDigest = keccak256(
            abi.encodePacked(
                msg.sender,
                tx.origin,
                salt,
                viaDelegate,
                IWraithKernel(kernel).pulseDigest(),
                contextDigest,
                writeNonce
            )
        );
        choiceWindow =
            uint256(
                keccak256(
                    abi.encodePacked(
                        armedDigest,
                        viaDelegate ? uint256(0xD1) : uint256(0x11)
                    )
                )
            ) %
            3;
        stageTicket = keccak256(
            abi.encodePacked(
                armedDigest,
                msg.sender,
                tx.origin,
                viaDelegate,
                IWraithKernel(kernel).pulseDigest(),
                uint256(0x12)
            )
        );
        stagedSender = msg.sender;
        stageBound = false;
        armedReady = false;
    }

    function bindContext(bytes32 memo) external {
        _requireRoute();
        if (armedDigest == bytes32(0)) revert StageRequired();
        if (stagedSender != msg.sender)
            revert StageActorMismatch(stagedSender, msg.sender);

        bool viaDelegate = address(this) != contextSelf;
        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                stageTicket,
                IWraithKernel(kernel).pulseDigest(),
                msg.sender,
                viaDelegate ? uint256(0xB2) : uint256(0xB1)
            )
        );
        if (memo != expectedMemo) revert BadMemo();

        stageBound = true;
        stageTicket = keccak256(
            abi.encodePacked(stageTicket, memo, viaDelegate, "bind")
        );
    }

    function armContext(bytes32 memo) external {
        _requireRoute();
        if (armedDigest == bytes32(0) || !stageBound) revert StageRequired();
        if (stagedSender != msg.sender)
            revert StageActorMismatch(stagedSender, msg.sender);

        bool viaDelegate = address(this) != contextSelf;
        bytes32 expectedMemo = viaDelegate
            ? keccak256(
                abi.encodePacked(
                    stageTicket,
                    armedDigest,
                    IWraithSurvey(survey).surveyDigest(),
                    msg.sender,
                    uint256(0xA2)
                )
            )
            : keccak256(
                abi.encodePacked(
                    stageTicket,
                    armedDigest,
                    IWraithKernel(kernel).auditDigest(),
                    msg.sender,
                    uint256(0xA1)
                )
            );
        if (memo != expectedMemo) revert BadMemo();
        if (viaDelegate && !IWraithSurvey(survey).surveyCommitted())
            revert StageRequired();

        armedReady = true;
        stageTicket = keccak256(
            abi.encodePacked(stageTicket, memo, viaDelegate, "arm")
        );
    }

    function writeContext(uint256 choice, bytes32 memo) external {
        _requireRoute();
        if (armedDigest == bytes32(0) || !stageBound || !armedReady)
            revert StageRequired();
        if (stagedSender != msg.sender)
            revert StageActorMismatch(stagedSender, msg.sender);

        bool viaDelegate = address(this) != contextSelf;
        uint256 expectedChoice = viaDelegate
            ? choiceWindow
            : ((choiceWindow + 2) % 3);
        if (choice != expectedChoice) revert BadChoice(expectedChoice, choice);

        bytes32 expectedMemo;
        if (viaDelegate) {
            if (!IWraithSurvey(survey).surveyCommitted())
                revert StageRequired();
            if (
                !WraithContextLogic(implementation).usedDirectPath() ||
                WraithContextLogic(implementation).contextDigest() == bytes32(0)
            ) {
                revert StageRequired();
            }
            expectedMemo = keccak256(
                abi.encodePacked(
                    stageTicket,
                    armedDigest,
                    IWraithSurvey(survey).surveyDigest(),
                    WraithContextLogic(implementation).contextDigest(),
                    msg.sender,
                    uint256(0x22)
                )
            );
            if (memo != expectedMemo) revert BadMemo();
            value = targetValue;
            usedDelegatePath = true;
        } else {
            expectedMemo = keccak256(
                abi.encodePacked(
                    stageTicket,
                    armedDigest,
                    IWraithKernel(kernel).pulseDigest(),
                    msg.sender,
                    uint256(0x11)
                )
            );
            if (memo != expectedMemo) revert BadMemo();
            value = targetValue ^ uint256(0xBEEF);
            usedDirectPath = true;
        }

        seenSender = msg.sender;
        seenOrigin = tx.origin;
        writeNonce += 1;
        lastTraceHash = keccak256(
            abi.encodePacked(msg.sender, tx.origin, value, viaDelegate)
        );
        contextDigest = keccak256(
            abi.encodePacked(
                armedDigest,
                lastTraceHash,
                value,
                viaDelegate,
                writeNonce,
                msg.sender,
                uint256(0x33)
            )
        );

        armedDigest = bytes32(0);
        stageTicket = bytes32(0);
        stageBound = false;
        armedReady = false;
        stagedSender = address(0);
        choiceWindow = 0;
    }

    function _requireRoute() internal view {
        if (tx.origin != owner) revert LearnerOriginOnly(owner, tx.origin);
        if (msg.sender == tx.origin || msg.sender.code.length == 0)
            revert Accessgrant();
    }
}

contract WraithContextProxy is WraithContextStorage {
    error AlreadyInitialized();

    function initialize(
        address logic_,
        address learner_,
        address kernel_,
        address survey_,
        uint256 targetValue_
    ) external {
        if (initialized) revert AlreadyInitialized();
        initialized = true;
        implementation = logic_;
        owner = learner_;
        kernel = kernel_;
        survey = survey_;
        contextSelf = logic_;
        targetValue = targetValue_;
    }

    function mirrorStage(bytes32 salt) external {
        _delegate(
            abi.encodeWithSelector(
                WraithContextLogic.stageContext.selector,
                salt
            )
        );
    }

    function mirrorBind(bytes32 memo) external {
        _delegate(
            abi.encodeWithSelector(
                WraithContextLogic.bindContext.selector,
                memo
            )
        );
    }

    function mirrorArm(bytes32 memo) external {
        _delegate(
            abi.encodeWithSelector(WraithContextLogic.armContext.selector, memo)
        );
    }

    function mirrorWrite(uint256 choice, bytes32 memo) external {
        _delegate(
            abi.encodeWithSelector(
                WraithContextLogic.writeContext.selector,
                choice,
                memo
            )
        );
    }

    function _delegate(bytes memory data) internal {
        require(tx.origin == owner, "ERR");
        require(msg.sender != tx.origin && msg.sender.code.length > 0, "ERR");
        (bool ok, bytes memory ret) = implementation.delegatecall(data);
        if (!ok) {
            assembly {
                revert(add(ret, 0x20), mload(ret))
            }
        }
    }
}
