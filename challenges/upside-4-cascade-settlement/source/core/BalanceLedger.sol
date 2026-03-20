// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {AssetToken} from "../token/AssetToken.sol";

contract BalanceLedger {
    error InvalidArrayLength();
    error ZeroAmount();
    error PolicyBandDisabled(bytes32 bandId);
    error MissingOpsMemo(address account);
    error ReserveCommitNotArmed(address account);
    error ReserveCommitPlanMismatch(bytes32 expected, bytes32 provided);
    error ReserveIntentIncomplete(address account);
    error ReserveRouteMismatch(bytes32 expected, bytes32 provided);
    error ReserveRouteNotPrimed(address account);
    error ReserveIntentNotStaged(address account);
    error ReserveIntentNotSealed(address account);
    error ReserveIntentSealMismatch(bytes32 expected, bytes32 provided);
    error LegacyReservePathDisabled();

    event ReserveCreditCommitted(
        address indexed account,
        uint256 statedAmount,
        uint256 netAmount,
        uint256 cumulativeStated,
        uint256 cumulativeNet
    );
    event ReserveRoutePrimed(
        address indexed account,
        bytes32 indexed bandId,
        uint8 indexed bucket,
        uint256 epoch,
        bytes32 routeDigest
    );
    event ReserveCommitArmed(
        address indexed account,
        bytes32 indexed planId,
        uint256 statedAmount,
        uint256 deadline,
        uint256 salt
    );
    event ReserveIntentStaged(
        address indexed account,
        bytes32 indexed intentDigest,
        bytes32 indexed routeDigest
    );
    event ReserveIntentSealed(
        address indexed account,
        bytes32 indexed intentSeal,
        bytes32 indexed intentDigest
    );
    event DirectDepositRecorded(
        address indexed account,
        uint256 amount,
        uint256 cumulativeStated
    );
    event PolicyBandUpdated(
        bytes32 indexed bandId,
        uint64 lower,
        uint64 upper,
        uint16 haircutBps,
        bool enabled
    );
    event FlowJournalAdded(
        address indexed account,
        uint256 amount,
        uint8 bucket
    );
    event EpochWeightCast(
        address indexed account,
        uint256 indexed epoch,
        uint256 weight
    );

    struct PolicyBand {
        uint64 lowerBound;
        uint64 upperBound;
        uint16 haircutBps;
        bool enabled;
    }

    struct ReserveCommitPlan {
        uint256 statedAmount;
        uint256 deadline;
        uint256 salt;
        bytes32 routeDigest;
        uint8 v;
        bytes32 r;
        bytes32 s;
        bool armed;
    }

    struct ReserveRoute {
        bytes32 bandId;
        uint8 bucket;
        uint256 epoch;
        bytes32 memoHash;
        bytes32 routeDigest;
        bool primed;
    }

    AssetToken public immutable asset;

    uint256 public totalStatedCredit;
    uint256 public totalNetReceived;

    mapping(address => uint256) public statedCreditByAccount;
    mapping(address => uint256) public netReceivedByAccount;
    mapping(address => ReserveCommitPlan) public reserveCommitPlanByAccount;
    mapping(address => bytes32) public reserveCommitPlanIdByAccount;
    mapping(address => ReserveRoute) public reserveRouteByAccount;
    mapping(address => bytes32) public reserveIntentDigestByAccount;
    mapping(address => bytes32) public reserveIntentSealByAccount;
    mapping(address => bytes32) public lastCommittedIntentSealByAccount;
    mapping(address => bytes32) public lastCommittedRouteDigestByAccount;

    mapping(bytes32 => PolicyBand) public policyBandById;
    mapping(address => mapping(uint8 => uint256)) public flowJournalByBucket;
    mapping(address => mapping(uint256 => uint256)) public epochWeightByAccount;
    mapping(address => uint256) public syntheticHealthScore;
    mapping(address => bytes32) public opsMemoByAccount;

    constructor(address asset_) {
        asset = AssetToken(asset_);
    }

    function tuneHarbor(
        bytes32 bandId,
        uint8 bucket,
        uint256 epoch
    ) external returns (bytes32 routeDigest) {
        PolicyBand memory band = policyBandById[bandId];
        if (!band.enabled) revert PolicyBandDisabled(bandId);

        bytes32 memoHash = opsMemoByAccount[msg.sender];
        if (memoHash == bytes32(0)) revert MissingOpsMemo(msg.sender);

        routeDigest = keccak256(
            abi.encodePacked(
                "cascade-reserve-route",
                block.chainid,
                address(this),
                msg.sender,
                bandId,
                bucket,
                epoch,
                band.lowerBound,
                band.upperBound,
                band.haircutBps,
                flowJournalByBucket[msg.sender][bucket],
                epochWeightByAccount[msg.sender][epoch],
                syntheticHealthScore[msg.sender],
                memoHash
            )
        );

        reserveRouteByAccount[msg.sender] = ReserveRoute({
            bandId: bandId,
            bucket: bucket,
            epoch: epoch,
            memoHash: memoHash,
            routeDigest: routeDigest,
            primed: true
        });

        emit ReserveRoutePrimed(msg.sender, bandId, bucket, epoch, routeDigest);
    }

    function castHarbor(
        uint256 statedAmount,
        uint256 deadline,
        uint256 salt,
        bytes32 intentSeal,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external returns (bytes32 planId) {
        if (statedAmount == 0) revert ZeroAmount();
        if (
            opsMemoByAccount[msg.sender] == bytes32(0) ||
            syntheticHealthScore[msg.sender] == 0
        ) {
            revert ReserveIntentIncomplete(msg.sender);
        }
        ReserveRoute memory route = reserveRouteByAccount[msg.sender];
        if (!route.primed) revert ReserveRouteNotPrimed(msg.sender);
        if (reserveIntentDigestByAccount[msg.sender] == bytes32(0))
            revert ReserveIntentNotStaged(msg.sender);
        bytes32 expectedIntentSeal = reserveIntentSealByAccount[msg.sender];
        if (expectedIntentSeal == bytes32(0))
            revert ReserveIntentNotSealed(msg.sender);
        if (intentSeal != expectedIntentSeal)
            revert ReserveIntentSealMismatch(expectedIntentSeal, intentSeal);

        planId = keccak256(
            abi.encodePacked(
                "cascade-reserve-commit",
                block.chainid,
                address(this),
                msg.sender,
                route.routeDigest,
                intentSeal,
                statedAmount,
                deadline,
                salt,
                opsMemoByAccount[msg.sender],
                syntheticHealthScore[msg.sender]
            )
        );

        reserveCommitPlanByAccount[msg.sender] = ReserveCommitPlan({
            statedAmount: statedAmount,
            deadline: deadline,
            salt: salt,
            routeDigest: route.routeDigest,
            v: v,
            r: r,
            s: s,
            armed: true
        });
        reserveCommitPlanIdByAccount[msg.sender] = planId;

        emit ReserveCommitArmed(
            msg.sender,
            planId,
            statedAmount,
            deadline,
            salt
        );
    }

    function castHarbor(
        uint256,
        uint256,
        uint256,
        uint8,
        bytes32,
        bytes32
    ) external pure returns (bytes32) {
        revert LegacyReservePathDisabled();
    }

    function uncorkHarbor(bytes32 planId) external {
        ReserveCommitPlan storage plan = reserveCommitPlanByAccount[msg.sender];
        if (!plan.armed) revert ReserveCommitNotArmed(msg.sender);

        bytes32 expectedPlanId = reserveCommitPlanIdByAccount[msg.sender];
        if (planId != expectedPlanId)
            revert ReserveCommitPlanMismatch(expectedPlanId, planId);
        bytes32 currentRouteDigest = reserveRouteByAccount[msg.sender]
            .routeDigest;
        if (plan.routeDigest != currentRouteDigest) {
            revert ReserveRouteMismatch(currentRouteDigest, plan.routeDigest);
        }

        address reserve = asset.reserveAccount();
        asset.permit(
            reserve,
            address(this),
            plan.statedAmount,
            plan.deadline,
            plan.salt,
            plan.v,
            plan.r,
            plan.s
        );

        uint256 beforeBal = asset.balanceOf(address(this));
        asset.transferFrom(reserve, address(this), plan.statedAmount);
        uint256 afterBal = asset.balanceOf(address(this));
        uint256 netAmount = afterBal - beforeBal;

        statedCreditByAccount[msg.sender] += plan.statedAmount;
        totalStatedCredit += plan.statedAmount;

        netReceivedByAccount[msg.sender] += netAmount;
        totalNetReceived += netAmount;

        lastCommittedIntentSealByAccount[
            msg.sender
        ] = reserveIntentSealByAccount[msg.sender];
        lastCommittedRouteDigestByAccount[msg.sender] = plan.routeDigest;
        delete reserveCommitPlanByAccount[msg.sender];
        delete reserveCommitPlanIdByAccount[msg.sender];
        delete reserveRouteByAccount[msg.sender];
        delete reserveIntentDigestByAccount[msg.sender];
        delete reserveIntentSealByAccount[msg.sender];

        emit ReserveCreditCommitted(
            msg.sender,
            plan.statedAmount,
            netAmount,
            statedCreditByAccount[msg.sender],
            netReceivedByAccount[msg.sender]
        );
    }

    function depositDirect(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        asset.transferFrom(msg.sender, address(this), amount);
        statedCreditByAccount[msg.sender] += amount;
        netReceivedByAccount[msg.sender] += amount;
        totalStatedCredit += amount;
        totalNetReceived += amount;
        emit DirectDepositRecorded(
            msg.sender,
            amount,
            statedCreditByAccount[msg.sender]
        );
    }

    function statedCreditOf(address account) external view returns (uint256) {
        return statedCreditByAccount[account];
    }

    function netReceivedOf(address account) external view returns (uint256) {
        return netReceivedByAccount[account];
    }

    function setPolicyBand(
        bytes32 bandId,
        uint64 lower,
        uint64 upper,
        uint16 haircutBps,
        bool enabled
    ) external {
        policyBandById[bandId] = PolicyBand({
            lowerBound: lower,
            upperBound: upper,
            haircutBps: haircutBps,
            enabled: enabled
        });
        emit PolicyBandUpdated(bandId, lower, upper, haircutBps, enabled);
    }

    function addFlowJournal(uint256 amount, uint8 bucket) external {
        flowJournalByBucket[msg.sender][bucket] += amount;
        uint256 updated = flowJournalByBucket[msg.sender][bucket];
        syntheticHealthScore[msg.sender] =
            (syntheticHealthScore[msg.sender] + updated + amount + bucket) %
            10_000;
        emit FlowJournalAdded(msg.sender, amount, bucket);
    }

    function castEpochWeight(uint256 epoch, uint256 weight) external {
        epochWeightByAccount[msg.sender][epoch] += weight;
        syntheticHealthScore[msg.sender] =
            (syntheticHealthScore[msg.sender] + (weight % 701) + (epoch % 97)) %
            10_000;
        emit EpochWeightCast(msg.sender, epoch, weight);
    }

    function rebalanceShadowScores(
        address[] calldata accounts,
        uint256[] calldata deltas
    ) external {
        if (accounts.length != deltas.length) revert InvalidArrayLength();
        for (uint256 i = 0; i < accounts.length; i++) {
            uint256 d = deltas[i];
            syntheticHealthScore[accounts[i]] =
                (syntheticHealthScore[accounts[i]] + d + i) %
                10_000;
        }
    }

    function setOpsMemo(bytes32 memoHash) external {
        opsMemoByAccount[msg.sender] = memoHash;
    }

    function sketchHarbor(
        bytes32 intentNote
    ) external returns (bytes32 intentDigest) {
        if (intentNote == bytes32(0)) revert MissingOpsMemo(msg.sender);

        ReserveRoute memory route = reserveRouteByAccount[msg.sender];
        if (!route.primed) revert ReserveRouteNotPrimed(msg.sender);
        if (
            opsMemoByAccount[msg.sender] == bytes32(0) ||
            syntheticHealthScore[msg.sender] == 0
        ) {
            revert ReserveIntentIncomplete(msg.sender);
        }

        PolicyBand memory band = policyBandById[route.bandId];
        intentDigest = keccak256(
            abi.encodePacked(
                "cascade-reserve-intent",
                block.chainid,
                address(this),
                msg.sender,
                route.routeDigest,
                route.bandId,
                route.bucket,
                route.epoch,
                band.haircutBps,
                flowJournalByBucket[msg.sender][route.bucket],
                epochWeightByAccount[msg.sender][route.epoch],
                syntheticHealthScore[msg.sender],
                opsMemoByAccount[msg.sender],
                intentNote
            )
        );

        reserveIntentDigestByAccount[msg.sender] = intentDigest;
        emit ReserveIntentStaged(msg.sender, intentDigest, route.routeDigest);
    }

    function bottleHarbor(
        bytes32 sealNote
    ) external returns (bytes32 intentSeal) {
        if (sealNote == bytes32(0)) revert ReserveIntentNotStaged(msg.sender);

        ReserveRoute memory route = reserveRouteByAccount[msg.sender];
        if (!route.primed) revert ReserveRouteNotPrimed(msg.sender);

        bytes32 intentDigest = reserveIntentDigestByAccount[msg.sender];
        if (intentDigest == bytes32(0))
            revert ReserveIntentNotStaged(msg.sender);

        intentSeal = keccak256(
            abi.encodePacked(
                "cascade-reserve-intent-seal",
                block.chainid,
                address(this),
                msg.sender,
                intentDigest,
                route.routeDigest,
                flowJournalByBucket[msg.sender][route.bucket],
                epochWeightByAccount[msg.sender][route.epoch],
                syntheticHealthScore[msg.sender],
                sealNote
            )
        );

        reserveIntentSealByAccount[msg.sender] = intentSeal;
        emit ReserveIntentSealed(msg.sender, intentSeal, intentDigest);
    }

    function previewAdjustedCredit(
        address account,
        bytes32 bandId
    ) external view returns (uint256) {
        PolicyBand memory p = policyBandById[bandId];
        if (!p.enabled) return statedCreditByAccount[account];
        uint256 base = statedCreditByAccount[account];
        uint256 haircut = (base * p.haircutBps) / 10_000;
        return base - haircut;
    }
}
