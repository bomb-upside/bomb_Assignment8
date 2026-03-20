// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {WraithRoute} from "./WraithRoute.sol";
import {IWraithSurvey, IWraithContextLogic, IWraithContextProxy, IWraithGate} from "./WraithInterfaces.sol";

contract WraithKernel is WraithRoute {
    error StageRequired();
    error InvalidNote();
    error InvalidMemo();
    error OperatorMismatch(address expected, address actual);
    error ModulesAlreadyBound();

    bytes32 internal constant _STATEKEY_SLOT = keccak256("WRAITH_SWITCHYARD_KERNEL_STATEKEY");

    bytes32 public seed;
    address public helper;
    address public operator;
    address public survey;
    address public logic;
    address public proxy;
    address public gate;

    bool public auditSeen;
    bool public staticSeen;
    bool public delegateSeen;
    bool public settled;
    bool public modulesBound;

    bytes32 public auditDigest;
    bytes32 public staticDigest;
    bytes32 public pulseDigest;
    bytes32 public expectedStateKey;
    bytes32 public finalDigest;
    address public lastOrigin;

    function initialize(address learner_, bytes32 seed_) external {
        _initializeRoute(learner_);
        seed = seed_;
        helper = address(new WraithKernelHelper());
        _setStateKey(keccak256(abi.encodePacked(seed_, "WRAITH_BOOT")));
    }

    function bindModules(address survey_, address logic_, address proxy_, address gate_) external {
        if (modulesBound) revert ModulesAlreadyBound();
        survey = survey_;
        logic = logic_;
        proxy = proxy_;
        gate = gate_;
        modulesBound = true;
    }

    function auditCall(bytes32 note, bytes32 memo) external learnerRouteOnly returns (bytes32 digest) {
        _bindOperator();
        if (auditSeen) revert StageRequired();

        bytes32 expectedNote = keccak256(abi.encodePacked(seed, msg.sender, address(this), "WRAITH_AUDIT"));
        if (note != expectedNote) revert InvalidNote();

        bytes32 expectedMemo = keccak256(abi.encodePacked(expectedNote, helper, msg.sender, address(this), uint256(0x11)));
        if (memo != expectedMemo) revert InvalidMemo();

        bytes32 cached = WraithKernelHelper(helper).cacheNote(note);
        if (WraithKernelHelper(helper).shadow() != note) revert InvalidMemo();

        auditSeen = true;
        auditDigest = keccak256(abi.encodePacked(expectedNote, cached, msg.sender, tx.origin, uint256(0x12)));
        lastOrigin = tx.origin;
        return auditDigest;
    }

    function guardStatic(bytes32 memo) external learnerRouteOnly returns (bytes32 digest) {
        _assertOperator();
        if (!auditSeen || staticSeen) revert StageRequired();

        bytes32 probeRight = bytes32(uint256(0x21));
        bytes32 expectedProbe = keccak256(abi.encodePacked(auditDigest, probeRight, address(this), helper, uint256(0x22)));
        bytes32 expectedMemo = keccak256(abi.encodePacked(auditDigest, expectedProbe, msg.sender, operator, uint256(0x23)));
        if (memo != expectedMemo) revert InvalidMemo();

        bytes32 response = WraithKernelHelper(helper).probe(auditDigest, probeRight);
        if (response != expectedProbe) revert InvalidMemo();

        staticSeen = true;
        staticDigest = keccak256(abi.encodePacked(expectedProbe, auditDigest, msg.sender, tx.origin, uint256(0x24)));
        lastOrigin = tx.origin;
        return staticDigest;
    }

    function pulseDelegate(bytes32 memo) external learnerRouteOnly returns (bytes32 digest) {
        _assertOperator();
        if (!auditSeen || !staticSeen || delegateSeen) revert StageRequired();

        bytes32 pulseInput = keccak256(abi.encodePacked(auditDigest, staticDigest, msg.sender, tx.origin, uint256(0x31)));
        bytes32 delegateSeed = keccak256(abi.encodePacked(pulseInput, operator, helper, uint256(0x32)));
        bytes32 expectedMemo = keccak256(abi.encodePacked(delegateSeed, pulseInput, msg.sender, operator, uint256(0x33)));
        if (memo != expectedMemo) revert InvalidMemo();

        expectedStateKey = keccak256(abi.encodePacked(delegateSeed, pulseInput, msg.sender, address(this), uint256(0x34)));
        (bool ok, bytes memory ret) =
            helper.delegatecall(abi.encodeCall(WraithKernelHelper.commitFrame, (delegateSeed, pulseInput)));
        if (!ok) {
            assembly {
                revert(add(ret, 0x20), mload(ret))
            }
        }
        if (stateKey() != expectedStateKey) revert InvalidMemo();

        delegateSeen = true;
        pulseDigest = keccak256(
            abi.encodePacked(expectedStateKey, delegateSeed, auditDigest, staticDigest, msg.sender, uint256(0x35))
        );
        lastOrigin = tx.origin;
        return pulseDigest;
    }

    function settleKernel(bytes32 memo) external learnerRouteOnly returns (bytes32 digest) {
        _assertOperator();
        if (!delegateSeen || settled || !modulesBound) revert StageRequired();
        if (
            !IWraithSurvey(survey).dispatchComplete() || !IWraithGate(gate).windowSealed() || !IWraithContextLogic(logic).usedDirectPath()
                || !IWraithContextProxy(proxy).usedDelegatePath()
        ) {
            revert StageRequired();
        }

        bytes32 expectedMemo = keccak256(
            abi.encodePacked(
                pulseDigest,
                IWraithSurvey(survey).dispatchDigest(),
                IWraithContextLogic(logic).contextDigest(),
                IWraithContextProxy(proxy).contextDigest(),
                IWraithGate(gate).windowDigest(),
                stateKey(),
                msg.sender,
                uint256(0x51)
            )
        );
        if (memo != expectedMemo) revert InvalidMemo();

        settled = true;
        finalDigest = keccak256(
            abi.encodePacked(
                expectedMemo,
                pulseDigest,
                IWraithSurvey(survey).dispatchDigest(),
                IWraithContextLogic(logic).contextDigest(),
                IWraithContextProxy(proxy).contextDigest(),
                IWraithGate(gate).windowDigest(),
                msg.sender,
                uint256(0x52)
            )
        );
        lastOrigin = tx.origin;
        return finalDigest;
    }

    function stateKey() public view returns (bytes32 current) {
        bytes32 slot = _STATEKEY_SLOT;
        assembly {
            current := sload(slot)
        }
    }

    function _setStateKey(bytes32 nextValue) internal {
        bytes32 slot = _STATEKEY_SLOT;
        assembly {
            sstore(slot, nextValue)
        }
    }

    function _bindOperator() internal {
        if (operator == address(0)) {
            operator = msg.sender;
        } else if (operator != msg.sender) {
            revert OperatorMismatch(operator, msg.sender);
        }
    }

    function _assertOperator() internal view {
        if (operator == address(0)) revert StageRequired();
        if (operator != msg.sender) revert OperatorMismatch(operator, msg.sender);
    }
}

contract WraithKernelHelper {
    bytes32 internal constant _STATEKEY_SLOT = keccak256("WRAITH_SWITCHYARD_KERNEL_STATEKEY");

    bytes32 public shadow;

    function cacheNote(bytes32 note) external returns (bytes32 receipt) {
        shadow = note;
        receipt = keccak256(abi.encodePacked(note, msg.sender, address(this), uint256(0x01)));
    }

    function probe(bytes32 left, bytes32 right) external view returns (bytes32 receipt) {
        receipt = keccak256(abi.encodePacked(left, right, msg.sender, address(this), uint256(0x22)));
    }

    function commitFrame(bytes32 delegateSeed, bytes32 pulseInput) external {
        bytes32 nextValue = keccak256(abi.encodePacked(delegateSeed, pulseInput, msg.sender, address(this), uint256(0x34)));
        bytes32 slot = _STATEKEY_SLOT;
        assembly {
            sstore(slot, nextValue)
        }
    }
}
