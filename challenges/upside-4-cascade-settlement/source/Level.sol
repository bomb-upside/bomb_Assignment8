// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {AssetToken} from "./token/AssetToken.sol";
import {BalanceLedger} from "./core/BalanceLedger.sol";
import {PayoutHub} from "./core/PayoutHub.sol";
import {WorkflowRouter} from "./core/WorkflowRouter.sol";

contract Level {
    error AlreadyEnrolled();
    error NotPrimaryUser(address caller, address expected);
    error ActorMustBeContract(address actor);

    event Enrolled(address indexed primaryUser);
    event ActiveActorSet(address indexed primaryUser, address indexed actor);
    event OpsTick(
        address indexed caller,
        uint256 indexed tickId,
        bytes32 digest
    );

    uint256 public constant TARGET_DELTA = 100_000 ether;
    uint256 public constant RESERVE_MINT = 120_000 ether;
    uint256 public constant PAYOUT_MINT = 260_000 ether;
    uint256 public constant MIN_SETTLEMENT_THROUGHPUT_BPS = 10_001;

    AssetToken public immutable asset;
    BalanceLedger public immutable ledger;
    PayoutHub public immutable payout;
    WorkflowRouter public immutable router;

    address public primaryUser;
    bool public isEnrolled;

    mapping(address => address) public activeActorByUser;
    mapping(address => uint256) public realizedBaseByUser;

    uint256 public opsTickId;
    mapping(uint256 => bytes32) public opsDigestByTick;
    mapping(address => uint256) public opsScore;

    constructor() payable {
        asset = new AssetToken(
            "System Asset",
            "AST",
            address(this),
            address(this),
            address(0x000000000000000000000000000000000000dEaD)
        );
        ledger = new BalanceLedger(address(asset));
        payout = new PayoutHub(address(asset), address(ledger));
        router = new WorkflowRouter(
            address(asset),
            address(ledger),
            address(payout)
        );

        asset.setAuthorizedPuller(address(ledger));
        asset.setFeeExemptStatus(address(payout), true);
        asset.setFeeExemptStatus(address(router), true);

        asset.mint(address(this), RESERVE_MINT);
        asset.mint(address(payout), PAYOUT_MINT);
        payout.setWorkflowRouter(address(router));
        payout.syncReserveStart();
    }

    function enroll() external returns (bool) {
        if (isEnrolled) revert AlreadyEnrolled();
        isEnrolled = true;
        primaryUser = tx.origin;

        activeActorByUser[primaryUser] = primaryUser;
        realizedBaseByUser[primaryUser] = payout.glowByAccount(primaryUser);

        emit Enrolled(primaryUser);
        return true;
    }

    function setActiveActor(address actor) external returns (bool) {
        if (tx.origin != primaryUser)
            revert NotPrimaryUser(tx.origin, primaryUser);
        if (actor.code.length == 0) revert ActorMustBeContract(actor);

        activeActorByUser[primaryUser] = actor;
        realizedBaseByUser[primaryUser] = payout.glowByAccount(actor);

        emit ActiveActorSet(primaryUser, actor);
        return true;
    }

    function getRuntimeConfig()
        external
        view
        returns (
            address assetAddress,
            address ledgerAddress,
            address payoutAddress,
            address routerAddress,
            address reserveAddress,
            uint256 targetDelta,
            uint256 reserveMint,
            uint256 payoutMint
        )
    {
        return (
            address(asset),
            address(ledger),
            address(payout),
            address(router),
            address(this),
            TARGET_DELTA,
            RESERVE_MINT,
            PAYOUT_MINT
        );
    }

    function isSolved() external view returns (bool) {
        if (!isEnrolled || primaryUser == address(0)) return false;

        address actor = activeActorByUser[primaryUser];
        uint256 baseline = realizedBaseByUser[primaryUser];
        uint256 realized = payout.glowByAccount(actor);
        if (realized < baseline) return false;

        uint256 realizedDelta = realized - baseline;
        uint256 accountedOut = payout.sootByAccount(actor);

        bool accountingGap = ledger.statedCreditByAccount(actor) >
            ledger.netReceivedByAccount(actor);
        uint256 reserveBefore = payout.harborStart();
        uint256 reserveNowBal = asset.balanceOf(address(payout));
        bool reserveDrained = reserveBefore > reserveNowBal &&
            (reserveBefore - reserveNowBal) >= TARGET_DELTA;
        bool qualityGate = _settlementThroughputBps(realized, accountedOut) >=
            MIN_SETTLEMENT_THROUGHPUT_BPS;

        return
            accountingGap &&
            reserveDrained &&
            realizedDelta >= TARGET_DELTA &&
            qualityGate;
    }

    function _settlementThroughputBps(
        uint256 realizedOut,
        uint256 accountedOut
    ) internal pure returns (uint256) {
        if (realizedOut == 0) return 0;
        if (accountedOut == 0) return type(uint256).max;
        return (realizedOut * 10_000) / accountedOut;
    }

    function publishOpsDigest(bytes32 digest) external {
        opsTickId += 1;
        opsDigestByTick[opsTickId] = digest;
        opsScore[msg.sender] =
            (opsScore[msg.sender] +
                uint256(digest) +
                opsTickId +
                block.timestamp) %
            1_000_000;
        emit OpsTick(msg.sender, opsTickId, digest);
    }
}
