// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {AssetToken} from "../token/AssetToken.sol";
import {BalanceLedger} from "./BalanceLedger.sol";
import {IPayoutHook} from "../interfaces/IPayoutHook.sol";

interface IWorkflowRouterView {
    function latestBellByOperator(
        address operator
    ) external view returns (bytes32);
    function latestCurtainByAccount(
        address account
    ) external view returns (bytes32);
    function latestWaxByAccount(
        address account
    ) external view returns (bytes32);
    function murmurByAccount(address account) external view returns (uint256);
}

contract PayoutHub {
    error NotAdmin(address caller);
    error InvalidAmount(uint256 amount);
    error QuotaExceeded(uint256 remaining, uint256 requested);
    error CallbackDepthExceeded(uint8 depth, uint8 maxDepth);
    error InvalidArrayLength();
    error QuotaSyncNotArmed(address account);
    error QuotaSyncTicketMismatch(bytes32 expected, bytes32 provided);
    error PayoutNotArmed(address account);
    error PayoutTicketMismatch(bytes32 expected, bytes32 provided);
    error WorkflowRouterNotConfigured();
    error QuotaContextMismatch(bytes32 expected, bytes32 provided);
    error VenueNotEnabled(bytes32 venueId);
    error HeartbeatMissing(address account);
    error NettingBatchMissing(bytes32 batchId);
    error PayoutReleaseNotArmed(address account);
    error PayoutReleaseTicketMismatch(bytes32 expected, bytes32 provided);
    error PayoutReleaseHashMismatch(bytes32 expected, bytes32 provided);
    error TaskDigestMissing(address account);
    error TaskDigestMismatch(bytes32 expected, bytes32 provided);
    error ReserveSealMismatch(bytes32 expected, bytes32 provided);
    error TaskSealMismatch(bytes32 expected, bytes32 provided);
    error QuotaThreadMissing(address account);
    error QuotaThreadNoteMismatch(bytes32 expected, bytes32 provided);
    error QuotaThreadDigestMismatch(bytes32 expected, bytes32 provided);
    error QuotaThreadHandoffMismatch(bytes32 expected, bytes32 provided);
    error QuotaThreadDigestHandoffMismatch(bytes32 expected, bytes32 provided);
    error PayoutReleaseSealMissing(address account);
    error PayoutReleaseNoteMismatch(bytes32 expected, bytes32 provided);
    error PayoutReleaseSealMismatch(bytes32 expected, bytes32 provided);
    error PayoutTicketHandoffMismatch(bytes32 expected, bytes32 provided);
    error CallbackWindowSealMismatch(bytes32 expected, bytes32 provided);
    error LegacyQuotaPathDisabled();
    error LegacyPayoutPathDisabled();

    event QuotaSynced(
        address indexed account,
        uint256 statedCredit,
        uint256 quota
    );
    event QuotaSyncArmed(
        address indexed operator,
        address indexed account,
        bytes32 indexed ticket,
        uint256 statedCredit,
        bytes32 context
    );
    event QuotaThreadCommitted(address indexed account, bytes32 indexed digest);
    event PayoutArmed(
        address indexed account,
        bytes32 indexed ticket,
        uint256 amount,
        bytes callbackData
    );
    event PayoutReleaseArmed(
        address indexed account,
        bytes32 indexed ticket,
        bytes32 indexed venueId,
        bytes32 batchId,
        bytes32 laneHash
    );
    event PayoutReleaseSealed(address indexed account, bytes32 indexed digest);
    event PayoutRequested(
        address indexed account,
        uint256 amount,
        uint256 consumedAfter,
        uint256 realizedAfter
    );
    event ReserveStartSynced(uint256 baseline);
    event PayoutRatioSet(uint16 bps);
    event WorkflowRouterSet(address indexed router);

    event VenueStatusSet(bytes32 indexed venueId, bool enabled);
    event HeartbeatPushed(
        address indexed operator,
        uint256 latencyMs,
        uint256 seqNo
    );
    event NettingBatchApplied(
        address indexed operator,
        uint256 entries,
        uint256 checksum
    );

    AssetToken public immutable asset;
    BalanceLedger public immutable ledger;
    address public admin;
    address public workflowRouter;

    uint16 public payoutRatioBps = 5_000;
    uint8 public callbackDepthLimit = 2;

    uint256 public harborStart;
    uint256 public totalSent;

    struct QuotaSyncPlan {
        uint256 statedCredit;
        bytes32 context;
        bytes32 ticket;
        bytes32 reserveSeal;
        bytes32 taskSeal;
        bool armed;
    }

    struct PayoutPlan {
        uint256 amount;
        bytes callbackData;
        bytes32 ticket;
        bytes32 quotaThreadDigest;
        bool armed;
    }

    struct PayoutReleasePlan {
        bytes32 venueId;
        bytes32 batchId;
        bytes32 laneHash;
        bytes32 ticket;
        bytes32 taskSeal;
        bool armed;
    }

    mapping(address => uint256) public lanternByAccount;
    mapping(address => uint256) public sootByAccount;
    mapping(address => uint256) public glowByAccount;
    mapping(address => uint8) public callbackDepthByAccount;
    mapping(address => QuotaSyncPlan) public quotaSyncPlanByAccount;
    mapping(address => bytes32) public quotaThreadDigestByAccount;
    mapping(address => bytes32) public lastQuotaThreadDigestByAccount;
    mapping(address => PayoutPlan) public payoutPlanByAccount;
    mapping(address => PayoutReleasePlan) public payoutReleasePlanByAccount;
    mapping(address => bytes32) public payoutReleaseSealByAccount;

    mapping(bytes32 => bool) public venueEnabled;
    mapping(address => uint256) public pulseByOperator;
    mapping(address => uint256) public staticByOperator;
    mapping(bytes32 => uint256) public hushByBatch;

    constructor(address asset_, address ledger_) {
        asset = AssetToken(asset_);
        ledger = BalanceLedger(ledger_);
        admin = msg.sender;
    }

    modifier onlyAdmin() {
        if (msg.sender != admin) revert NotAdmin(msg.sender);
        _;
    }

    function syncReserveStart() external onlyAdmin {
        harborStart = asset.balanceOf(address(this));
        emit ReserveStartSynced(harborStart);
    }

    function setPayoutRatioBps(uint16 bps) external onlyAdmin {
        require(bps > 0 && bps <= 9_000, "ERR");
        payoutRatioBps = bps;
        emit PayoutRatioSet(bps);
    }

    function setWorkflowRouter(address router_) external onlyAdmin {
        workflowRouter = router_;
        emit WorkflowRouterSet(router_);
    }

    function tuneChoir(
        address account,
        bytes32 context,
        bytes32 taskDigest,
        bytes32 reserveSeal,
        bytes32 taskSeal
    ) external returns (bytes32 ticket) {
        if (workflowRouter == address(0)) revert WorkflowRouterNotConfigured();
        uint256 statedCredit = ledger.statedCreditByAccount(account);
        IWorkflowRouterView router = IWorkflowRouterView(workflowRouter);
        bytes32 expectedTaskDigest = router.latestCurtainByAccount(account);
        if (expectedTaskDigest == bytes32(0)) revert TaskDigestMissing(account);
        if (taskDigest != expectedTaskDigest)
            revert TaskDigestMismatch(expectedTaskDigest, taskDigest);
        bytes32 expectedReserveSeal = ledger.lastCommittedIntentSealByAccount(
            account
        );
        if (reserveSeal != expectedReserveSeal)
            revert ReserveSealMismatch(expectedReserveSeal, reserveSeal);
        bytes32 expectedTaskSeal = router.latestWaxByAccount(account);
        if (taskSeal != expectedTaskSeal)
            revert TaskSealMismatch(expectedTaskSeal, taskSeal);
        bytes32 expectedContext = _deriveQuotaContext(account);
        if (context != expectedContext)
            revert QuotaContextMismatch(expectedContext, context);
        ticket = keccak256(
            abi.encodePacked(
                "cascade-quota-sync",
                block.chainid,
                address(this),
                msg.sender,
                account,
                statedCredit,
                expectedContext,
                reserveSeal,
                taskSeal,
                sootByAccount[account],
                glowByAccount[account]
            )
        );

        quotaSyncPlanByAccount[account] = QuotaSyncPlan({
            statedCredit: statedCredit,
            context: expectedContext,
            ticket: ticket,
            reserveSeal: reserveSeal,
            taskSeal: taskSeal,
            armed: true
        });

        emit QuotaSyncArmed(
            msg.sender,
            account,
            ticket,
            statedCredit,
            expectedContext
        );
    }

    function tuneChoir(
        address,
        bytes32,
        bytes32
    ) external pure returns (bytes32) {
        revert LegacyQuotaPathDisabled();
    }

    function tuneChoir(address, bytes32) external pure returns (bytes32) {
        revert LegacyQuotaPathDisabled();
    }

    function pourChoir(
        address account,
        bytes32 ticket,
        bytes32 threadDigest
    ) public returns (uint256 quota) {
        QuotaSyncPlan storage plan = quotaSyncPlanByAccount[account];
        if (!plan.armed) revert QuotaSyncNotArmed(account);
        if (ticket != plan.ticket)
            revert QuotaSyncTicketMismatch(plan.ticket, ticket);
        bytes32 stagedThreadDigest = quotaThreadDigestByAccount[account];
        if (stagedThreadDigest == bytes32(0))
            revert QuotaThreadMissing(account);
        if (threadDigest != stagedThreadDigest)
            revert QuotaThreadHandoffMismatch(stagedThreadDigest, threadDigest);
        bytes32 expectedThreadDigest = _deriveQuotaThreadDigest(account, plan);
        if (threadDigest != expectedThreadDigest) {
            revert QuotaThreadDigestMismatch(
                expectedThreadDigest,
                threadDigest
            );
        }

        quota = (plan.statedCredit * payoutRatioBps) / 10_000;
        lanternByAccount[account] = quota;
        lastQuotaThreadDigestByAccount[account] = threadDigest;
        emit QuotaSynced(account, plan.statedCredit, quota);

        delete quotaSyncPlanByAccount[account];
        delete quotaThreadDigestByAccount[account];
    }

    function pourChoir(address, bytes32) external pure returns (uint256) {
        revert LegacyQuotaPathDisabled();
    }

    function braidChoir(bytes32 note) external returns (bytes32 digest) {
        QuotaSyncPlan storage plan = quotaSyncPlanByAccount[msg.sender];
        if (!plan.armed) revert QuotaSyncNotArmed(msg.sender);

        bytes32 expectedNote = _deriveQuotaThreadNote(msg.sender, plan);
        if (note != expectedNote)
            revert QuotaThreadNoteMismatch(expectedNote, note);

        digest = _deriveQuotaThreadDigest(msg.sender, plan);
        quotaThreadDigestByAccount[msg.sender] = digest;
        emit QuotaThreadCommitted(msg.sender, digest);
    }

    function wakeLantern(
        uint256 amount,
        bytes calldata callbackData,
        bytes32 quotaThreadDigest
    ) external returns (bytes32 ticket) {
        if (amount == 0) revert InvalidAmount(amount);
        bytes32 stagedQuotaThreadDigest = lastQuotaThreadDigestByAccount[
            msg.sender
        ];
        if (quotaThreadDigest != stagedQuotaThreadDigest) {
            revert QuotaThreadDigestHandoffMismatch(
                stagedQuotaThreadDigest,
                quotaThreadDigest
            );
        }

        ticket = keccak256(
            abi.encodePacked(
                "cascade-payout",
                block.chainid,
                address(this),
                msg.sender,
                amount,
                keccak256(callbackData),
                quotaThreadDigest,
                lanternByAccount[msg.sender],
                sootByAccount[msg.sender],
                glowByAccount[msg.sender]
            )
        );

        payoutPlanByAccount[msg.sender] = PayoutPlan({
            amount: amount,
            callbackData: callbackData,
            ticket: ticket,
            quotaThreadDigest: quotaThreadDigest,
            armed: true
        });

        emit PayoutArmed(msg.sender, ticket, amount, callbackData);
    }

    function wakeLantern(
        uint256,
        bytes calldata
    ) external pure returns (bytes32) {
        revert LegacyPayoutPathDisabled();
    }

    function chalkLantern(
        bytes32 venueId,
        bytes32 batchId,
        bytes32 laneHash,
        bytes32 payoutTicket,
        bytes32 taskSeal
    ) external returns (bytes32 ticket) {
        if (workflowRouter == address(0)) revert WorkflowRouterNotConfigured();
        if (!venueEnabled[venueId]) revert VenueNotEnabled(venueId);
        if (pulseByOperator[msg.sender] == 0)
            revert HeartbeatMissing(msg.sender);
        if (hushByBatch[batchId] == 0) revert NettingBatchMissing(batchId);

        bytes32 expectedLaneHash = _derivePayoutLaneHash(
            msg.sender,
            venueId,
            batchId
        );
        if (laneHash != expectedLaneHash)
            revert PayoutReleaseHashMismatch(expectedLaneHash, laneHash);

        PayoutPlan storage payoutPlan = payoutPlanByAccount[msg.sender];
        if (!payoutPlan.armed) revert PayoutNotArmed(msg.sender);
        if (payoutTicket != payoutPlan.ticket)
            revert PayoutTicketHandoffMismatch(payoutPlan.ticket, payoutTicket);
        bytes32 expectedTaskSeal = IWorkflowRouterView(workflowRouter)
            .latestWaxByAccount(msg.sender);
        if (taskSeal != expectedTaskSeal)
            revert TaskSealMismatch(expectedTaskSeal, taskSeal);

        ticket = keccak256(
            abi.encodePacked(
                "cascade-payout-release",
                block.chainid,
                address(this),
                msg.sender,
                payoutPlan.ticket,
                payoutPlan.quotaThreadDigest,
                taskSeal,
                laneHash,
                lanternByAccount[msg.sender],
                sootByAccount[msg.sender],
                glowByAccount[msg.sender]
            )
        );

        payoutReleasePlanByAccount[msg.sender] = PayoutReleasePlan({
            venueId: venueId,
            batchId: batchId,
            laneHash: laneHash,
            ticket: ticket,
            taskSeal: taskSeal,
            armed: true
        });
        delete payoutReleaseSealByAccount[msg.sender];

        emit PayoutReleaseArmed(msg.sender, ticket, venueId, batchId, laneHash);
    }

    function chalkLantern(
        bytes32,
        bytes32,
        bytes32,
        bytes32
    ) external pure returns (bytes32) {
        revert LegacyPayoutPathDisabled();
    }

    function chalkLantern(
        bytes32,
        bytes32,
        bytes32
    ) external pure returns (bytes32) {
        revert LegacyPayoutPathDisabled();
    }

    function waxLantern(bytes32 note) external returns (bytes32 digest) {
        PayoutPlan storage payoutPlan = payoutPlanByAccount[msg.sender];
        if (!payoutPlan.armed) revert PayoutNotArmed(msg.sender);
        PayoutReleasePlan storage releasePlan = payoutReleasePlanByAccount[
            msg.sender
        ];
        if (!releasePlan.armed) revert PayoutReleaseNotArmed(msg.sender);

        bytes32 expectedNote = _derivePayoutReleaseNote(
            msg.sender,
            releasePlan,
            payoutPlan
        );
        if (note != expectedNote)
            revert PayoutReleaseNoteMismatch(expectedNote, note);

        digest = _derivePayoutReleaseSeal(msg.sender, releasePlan, payoutPlan);
        payoutReleaseSealByAccount[msg.sender] = digest;
        emit PayoutReleaseSealed(msg.sender, digest);
    }

    function drawLantern(
        bytes32 ticket,
        bytes32 releaseSeal,
        bytes32 callbackWindowSeal
    ) external {
        PayoutPlan storage plan = payoutPlanByAccount[msg.sender];
        if (!plan.armed) revert PayoutNotArmed(msg.sender);
        PayoutReleasePlan storage releasePlan = payoutReleasePlanByAccount[
            msg.sender
        ];
        if (!releasePlan.armed) revert PayoutReleaseNotArmed(msg.sender);
        if (ticket != releasePlan.ticket)
            revert PayoutReleaseTicketMismatch(releasePlan.ticket, ticket);
        bytes32 expectedLaneHash = _derivePayoutLaneHash(
            msg.sender,
            releasePlan.venueId,
            releasePlan.batchId
        );
        if (releasePlan.laneHash != expectedLaneHash) {
            revert PayoutReleaseHashMismatch(
                expectedLaneHash,
                releasePlan.laneHash
            );
        }
        bytes32 stagedReleaseSeal = payoutReleaseSealByAccount[msg.sender];
        if (stagedReleaseSeal == bytes32(0))
            revert PayoutReleaseSealMissing(msg.sender);
        if (releaseSeal != stagedReleaseSeal)
            revert PayoutReleaseSealMismatch(stagedReleaseSeal, releaseSeal);
        bytes32 expectedReleaseSeal = _derivePayoutReleaseSeal(
            msg.sender,
            releasePlan,
            plan
        );
        if (releaseSeal != expectedReleaseSeal) {
            revert PayoutReleaseSealMismatch(expectedReleaseSeal, releaseSeal);
        }
        bytes32 expectedCallbackWindowSeal = _deriveCallbackWindowSeal(
            msg.sender,
            plan,
            releasePlan,
            releaseSeal
        );
        if (callbackWindowSeal != expectedCallbackWindowSeal) {
            revert CallbackWindowSealMismatch(
                expectedCallbackWindowSeal,
                callbackWindowSeal
            );
        }

        uint256 amount = plan.amount;
        bytes memory callbackData = plan.callbackData;

        uint256 consumed = sootByAccount[msg.sender];
        uint256 quota = lanternByAccount[msg.sender];
        uint256 next = consumed + amount;
        if (next > quota) revert QuotaExceeded(quota - consumed, amount);

        uint8 depth = callbackDepthByAccount[msg.sender];
        if (depth >= callbackDepthLimit)
            revert CallbackDepthExceeded(depth, callbackDepthLimit);

        callbackDepthByAccount[msg.sender] = depth + 1;
        require(asset.transfer(msg.sender, amount), "ERR");

        if (msg.sender.code.length > 0) {
            IPayoutHook(msg.sender).onPayout(amount, callbackData);
        }

        callbackDepthByAccount[msg.sender] = depth;
        sootByAccount[msg.sender] = next;
        glowByAccount[msg.sender] += amount;
        totalSent += amount;
        delete payoutPlanByAccount[msg.sender];
        delete payoutReleasePlanByAccount[msg.sender];
        delete payoutReleaseSealByAccount[msg.sender];

        emit PayoutRequested(
            msg.sender,
            amount,
            sootByAccount[msg.sender],
            glowByAccount[msg.sender]
        );
    }

    function drawLantern(bytes32, bytes32) external pure {
        revert LegacyPayoutPathDisabled();
    }

    function drawLantern(bytes32) external pure {
        revert LegacyPayoutPathDisabled();
    }

    function harborNow() external view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    function lightVenue(bytes32 venueId, bool enabled) external {
        venueEnabled[venueId] = enabled;
        emit VenueStatusSet(venueId, enabled);
    }

    function tapPulse(uint256 latencyMs) external {
        pulseByOperator[msg.sender] += 1;
        staticByOperator[msg.sender] =
            (staticByOperator[msg.sender] +
                latencyMs +
                pulseByOperator[msg.sender]) %
            1_000_000;
        emit HeartbeatPushed(
            msg.sender,
            latencyMs,
            pulseByOperator[msg.sender]
        );
    }

    function stirBatch(
        bytes32 batchId,
        address[] calldata accounts,
        uint256[] calldata values
    ) external {
        if (accounts.length != values.length) revert InvalidArrayLength();
        uint256 checksum;
        for (uint256 i = 0; i < accounts.length; i++) {
            checksum ^= uint256(uint160(accounts[i])) ^ values[i] ^ i;
            staticByOperator[accounts[i]] =
                (staticByOperator[accounts[i]] + values[i] + i) %
                1_000_000;
        }
        hushByBatch[batchId] = checksum;
        emit NettingBatchApplied(msg.sender, accounts.length, checksum);
    }

    function _deriveQuotaContext(
        address account
    ) internal view returns (bytes32) {
        IWorkflowRouterView router = IWorkflowRouterView(workflowRouter);
        bytes32 routeDigest = keccak256(
            abi.encodePacked(
                ledger.lastCommittedRouteDigestByAccount(account),
                router.latestBellByOperator(account),
                router.latestCurtainByAccount(account)
            )
        );
        bytes32 scoreDigest = keccak256(
            abi.encodePacked(
                router.murmurByAccount(account),
                ledger.syntheticHealthScore(account),
                ledger.opsMemoByAccount(account)
            )
        );
        return
            keccak256(
                abi.encodePacked(
                    "cascade-quota-context",
                    block.chainid,
                    address(this),
                    account,
                    routeDigest,
                    scoreDigest
                )
            );
    }

    function _derivePayoutLaneHash(
        address account,
        bytes32 venueId,
        bytes32 batchId
    ) internal view returns (bytes32) {
        IWorkflowRouterView router = IWorkflowRouterView(workflowRouter);
        bytes32 venueDigest = keccak256(
            abi.encodePacked(
                venueId,
                batchId,
                pulseByOperator[account],
                hushByBatch[batchId],
                staticByOperator[account]
            )
        );
        bytes32 balanceDigest = keccak256(
            abi.encodePacked(
                lanternByAccount[account],
                sootByAccount[account],
                glowByAccount[account],
                ledger.netReceivedByAccount(account),
                router.murmurByAccount(account),
                router.latestBellByOperator(account)
            )
        );
        return
            keccak256(
                abi.encodePacked(
                    "cascade-payout-lane",
                    block.chainid,
                    address(this),
                    account,
                    venueDigest,
                    balanceDigest
                )
            );
    }

    function _deriveQuotaThreadNote(
        address account,
        QuotaSyncPlan storage plan
    ) internal view returns (bytes32) {
        IWorkflowRouterView router = IWorkflowRouterView(workflowRouter);
        bytes32 routeDigest = keccak256(
            abi.encodePacked(
                ledger.lastCommittedRouteDigestByAccount(account),
                plan.context,
                plan.reserveSeal
            )
        );
        bytes32 routerDigest = keccak256(
            abi.encodePacked(
                router.latestBellByOperator(account),
                router.latestCurtainByAccount(account),
                plan.taskSeal,
                router.murmurByAccount(account)
            )
        );
        bytes32 balanceDigest = keccak256(
            abi.encodePacked(
                plan.statedCredit,
                plan.reserveSeal,
                plan.taskSeal,
                lanternByAccount[account],
                sootByAccount[account],
                glowByAccount[account]
            )
        );
        return
            keccak256(
                abi.encodePacked(
                    "cascade-quota-thread-note",
                    block.chainid,
                    address(this),
                    account,
                    plan.ticket,
                    routeDigest,
                    routerDigest,
                    balanceDigest
                )
            );
    }

    function _deriveQuotaThreadDigest(
        address account,
        QuotaSyncPlan storage plan
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    "cascade-quota-thread",
                    block.chainid,
                    address(this),
                    account,
                    _deriveQuotaThreadNote(account, plan)
                )
            );
    }

    function _derivePayoutReleaseNote(
        address account,
        PayoutReleasePlan storage releasePlan,
        PayoutPlan storage payoutPlan
    ) internal view returns (bytes32) {
        IWorkflowRouterView router = IWorkflowRouterView(workflowRouter);
        bytes32 payoutDigest = keccak256(
            abi.encodePacked(
                payoutPlan.ticket,
                payoutPlan.amount,
                keccak256(payoutPlan.callbackData),
                payoutPlan.quotaThreadDigest
            )
        );
        bytes32 releaseDigest = keccak256(
            abi.encodePacked(
                releasePlan.ticket,
                releasePlan.venueId,
                releasePlan.batchId,
                releasePlan.laneHash,
                releasePlan.taskSeal
            )
        );
        bytes32 accountDigest = keccak256(
            abi.encodePacked(
                payoutPlan.quotaThreadDigest,
                lanternByAccount[account],
                sootByAccount[account],
                glowByAccount[account],
                ledger.netReceivedByAccount(account),
                router.murmurByAccount(account),
                router.latestBellByOperator(account)
            )
        );
        return
            keccak256(
                abi.encodePacked(
                    "cascade-payout-release-note",
                    block.chainid,
                    address(this),
                    account,
                    payoutDigest,
                    releaseDigest,
                    accountDigest
                )
            );
    }

    function _derivePayoutReleaseSeal(
        address account,
        PayoutReleasePlan storage releasePlan,
        PayoutPlan storage payoutPlan
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    "cascade-payout-release-seal",
                    block.chainid,
                    address(this),
                    account,
                    _derivePayoutReleaseNote(account, releasePlan, payoutPlan)
                )
            );
    }

    function _deriveCallbackWindowSeal(
        address account,
        PayoutPlan storage payoutPlan,
        PayoutReleasePlan storage releasePlan,
        bytes32 releaseSeal
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    "cascade-callback-window",
                    block.chainid,
                    address(this),
                    account,
                    payoutPlan.ticket,
                    payoutPlan.quotaThreadDigest,
                    releasePlan.taskSeal,
                    ledger.lastCommittedIntentSealByAccount(account),
                    releaseSeal
                )
            );
    }
}
