// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {AssetToken} from "../token/AssetToken.sol";
import {BalanceLedger} from "./BalanceLedger.sol";
import {PayoutHub} from "./PayoutHub.sol";

contract WorkflowRouter {
    error InvalidArrayLength();
    error TaskNotOpen(bytes32 taskId);
    error NotTaskOwner(address caller, address expected);
    error TaskClosureNotStaged(bytes32 taskId);
    error TaskClosureDigestMismatch(bytes32 expected, bytes32 provided);
    error TaskOpenReserveMismatch(bytes32 expected, bytes32 provided);
    error TaskClosureSealMissing(bytes32 taskId);
    error TaskClosureSealMismatch(bytes32 expected, bytes32 provided);
    error LegacyWorkflowPathDisabled();

    event SnapshotPublished(address indexed account, uint256 score, uint256 quota, uint256 consumed);
    event TaskOpened(address indexed account, bytes32 indexed taskId, uint256 notional, uint256 leverageBps);
    event TaskClosureStaged(address indexed account, bytes32 indexed taskId, bytes32 closureDigest);
    event TaskClosureSealed(address indexed account, bytes32 indexed taskId, bytes32 closureSeal);
    event TaskClosed(address indexed account, bytes32 indexed taskId, uint256 pnlDelta);
    event DigestPushed(address indexed operator, bytes32 indexed digest, uint256 windowId);

    struct Task {
        address account;
        uint256 notional;
        uint256 leverageBps;
        bool open;
        uint64 openedAt;
    }

    AssetToken public immutable asset;
    BalanceLedger public immutable ledger;
    PayoutHub public immutable payout;

    mapping(bytes32 => Task) public taskById;
    mapping(bytes32 => bytes32) public openAnchorByTaskId;
    mapping(bytes32 => bytes32) public closeStageByTaskId;
    mapping(bytes32 => bytes32) public closeSealByTaskId;
    mapping(address => uint256) public digestWindowByOperator;
    mapping(address => bytes32) public latestBellByOperator;
    mapping(address => bytes32) public latestCurtainByAccount;
    mapping(address => bytes32) public latestWaxByAccount;
    mapping(address => uint256) public murmurByAccount;

    constructor(address asset_, address ledger_, address payout_) {
        asset = AssetToken(asset_);
        ledger = BalanceLedger(ledger_);
        payout = PayoutHub(payout_);
    }

    function publishAccountSnapshot(address account) external {
        uint256 score = murmurByAccount[account];
        uint256 quota = payout.lanternByAccount(account);
        uint256 consumed = payout.sootByAccount(account);
        emit SnapshotPublished(account, score, quota, consumed);
    }

    function raiseCurtain(bytes32 taskId, uint256 notional, uint256 leverageBps, bytes32 reserveSeal) public {
        bytes32 expectedReserveSeal = ledger.lastCommittedIntentSealByAccount(msg.sender);
        if (reserveSeal != expectedReserveSeal) revert TaskOpenReserveMismatch(expectedReserveSeal, reserveSeal);

        taskById[taskId] = Task({
            account: msg.sender,
            notional: notional,
            leverageBps: leverageBps,
            open: true,
            openedAt: uint64(block.timestamp)
        });
        openAnchorByTaskId[taskId] = keccak256(
            abi.encodePacked(
                "cascade-task-open",
                block.chainid,
                address(this),
                msg.sender,
                taskId,
                reserveSeal,
                ledger.lastCommittedRouteDigestByAccount(msg.sender),
                latestBellByOperator[msg.sender],
                murmurByAccount[msg.sender]
            )
        );
        murmurByAccount[msg.sender] = (murmurByAccount[msg.sender] + notional + leverageBps) % 1_000_000;
        emit TaskOpened(msg.sender, taskId, notional, leverageBps);
    }

    function raiseCurtain(bytes32, uint256, uint256) external pure {
        revert LegacyWorkflowPathDisabled();
    }

    function foldCurtain(bytes32 taskId, uint256 pnlDelta, bytes32 closeDigest, bytes32 closeSeal) public {
        Task storage t = taskById[taskId];
        if (!t.open) revert TaskNotOpen(taskId);
        if (t.account != msg.sender) revert NotTaskOwner(msg.sender, t.account);
        bytes32 stagedCloseDigest = closeStageByTaskId[taskId];
        if (stagedCloseDigest == bytes32(0)) revert TaskClosureNotStaged(taskId);
        if (closeDigest != stagedCloseDigest) revert TaskClosureDigestMismatch(stagedCloseDigest, closeDigest);
        bytes32 stagedCloseSeal = closeSealByTaskId[taskId];
        if (stagedCloseSeal == bytes32(0)) revert TaskClosureSealMissing(taskId);
        if (closeSeal != stagedCloseSeal) revert TaskClosureSealMismatch(stagedCloseSeal, closeSeal);
        t.open = false;
        murmurByAccount[msg.sender] = (murmurByAccount[msg.sender] + pnlDelta + t.notional) % 1_000_000;
        latestCurtainByAccount[msg.sender] = closeDigest;
        latestWaxByAccount[msg.sender] = closeSeal;
        delete openAnchorByTaskId[taskId];
        delete closeStageByTaskId[taskId];
        delete closeSealByTaskId[taskId];
        emit TaskClosed(msg.sender, taskId, pnlDelta);
    }

    function foldCurtain(bytes32, uint256, bytes32) external pure {
        revert LegacyWorkflowPathDisabled();
    }

    function foldCurtain(bytes32, uint256) external pure {
        revert LegacyWorkflowPathDisabled();
    }

    function sketchCurtain(bytes32 taskId, bytes32 closeNote) public returns (bytes32 closeDigest) {
        if (closeNote == bytes32(0)) revert TaskClosureNotStaged(taskId);

        Task storage t = taskById[taskId];
        if (!t.open) revert TaskNotOpen(taskId);
        if (t.account != msg.sender) revert NotTaskOwner(msg.sender, t.account);

        closeDigest = keccak256(
            abi.encodePacked(
                "cascade-task-closure",
                block.chainid,
                address(this),
                msg.sender,
                taskId,
                t.notional,
                t.leverageBps,
                openAnchorByTaskId[taskId],
                latestBellByOperator[msg.sender],
                murmurByAccount[msg.sender],
                closeNote
            )
        );

        closeStageByTaskId[taskId] = closeDigest;
        emit TaskClosureStaged(msg.sender, taskId, closeDigest);
    }

    function waxCurtain(bytes32 taskId, bytes32 closeSealNote) external returns (bytes32 closeSeal) {
        Task storage t = taskById[taskId];
        if (!t.open) revert TaskNotOpen(taskId);
        if (t.account != msg.sender) revert NotTaskOwner(msg.sender, t.account);

        bytes32 stagedCloseDigest = closeStageByTaskId[taskId];
        if (stagedCloseDigest == bytes32(0)) revert TaskClosureNotStaged(taskId);

        bytes32 expectedNote = keccak256(
            abi.encodePacked(
                "cascade-task-close-seal-note",
                block.chainid,
                address(this),
                msg.sender,
                taskId,
                openAnchorByTaskId[taskId],
                stagedCloseDigest,
                latestBellByOperator[msg.sender],
                murmurByAccount[msg.sender],
                t.notional,
                t.leverageBps,
                ledger.lastCommittedIntentSealByAccount(msg.sender)
            )
        );
        if (closeSealNote != expectedNote) revert TaskClosureSealMismatch(expectedNote, closeSealNote);

        closeSeal = keccak256(
            abi.encodePacked(
                "cascade-task-close-seal",
                block.chainid,
                address(this),
                msg.sender,
                taskId,
                stagedCloseDigest,
                openAnchorByTaskId[taskId],
                ledger.lastCommittedIntentSealByAccount(msg.sender)
            )
        );
        closeSealByTaskId[taskId] = closeSeal;
        emit TaskClosureSealed(msg.sender, taskId, closeSeal);
    }

    function ringBell(bytes32 digest) external {
        digestWindowByOperator[msg.sender] += 1;
        latestBellByOperator[msg.sender] = digest;
        emit DigestPushed(msg.sender, digest, digestWindowByOperator[msg.sender]);
    }

    function stirMurmur(address[] calldata accounts, uint256[] calldata scores) external {
        if (accounts.length != scores.length) revert InvalidArrayLength();
        for (uint256 i = 0; i < accounts.length; i++) {
            murmurByAccount[accounts[i]] = (murmurByAccount[accounts[i]] + scores[i] + i) % 1_000_000;
        }
    }

    function runCycle(uint256, uint256, uint256, uint8, bytes32, bytes32) external pure {
        revert LegacyWorkflowPathDisabled();
    }

    function quotePayoutHeadroom(address account) external view returns (uint256) {
        uint256 quota = payout.lanternByAccount(account);
        uint256 consumed = payout.sootByAccount(account);
        if (consumed >= quota) return 0;
        return quota - consumed;
    }
}
