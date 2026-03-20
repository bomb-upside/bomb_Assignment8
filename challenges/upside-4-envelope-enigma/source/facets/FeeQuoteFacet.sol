// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {IErrors} from "../interfaces/IErrors.sol";

contract FeeQuoteFacet {
    bytes32 constant FEE_QUOTE_STORE_POS =
        0x5e66d4825fbe2f3f30f8f8f8b6046cc087bb7073df53e0af261ef5a930872c3e;
    bytes32 constant OPS_TICKET_STORE_POS =
        0x1f66a53f4929f93508d79f0e26099516e4b98fe5106451f4b17b13a5ebbc0f17;

    struct Quote {
        address requester;
        uint128 amount;
        uint16 tierBps;
        uint64 requestedAt;
        uint64 lockUntil;
        bool locked;
        bool expired;
    }

    struct QuoteStorage {
        uint256 nextQuoteId;
        mapping(uint256 => Quote) quotes;
        mapping(address => uint256) latestQuoteByUser;
        mapping(address => uint256) quotePointsByUser;
        mapping(uint256 => bytes32) expiryStageByQuote;
        mapping(uint256 => bytes32) threadStageByQuote;
        mapping(uint256 => bytes32) expiredDigestByQuote;
        mapping(uint256 => bytes32) expirySealByQuote;
    }

    struct Ticket {
        address opener;
        bytes32 digest;
        uint64 openedAt;
        uint64 acknowledgedAt;
        uint8 severity;
        bool closed;
    }

    struct OpsStorage {
        uint256 nextTicketId;
        mapping(uint256 => Ticket) tickets;
        mapping(address => uint256) activeTicketByUser;
        mapping(address => uint256) opsScoreByUser;
        mapping(uint256 => bytes32) closeStageByTicket;
        mapping(uint256 => bytes32) closedDigestByTicket;
        mapping(uint256 => bytes32) closeSealByTicket;
    }

    struct QuoteThreadFrame {
        uint128 amount;
        uint16 tierBps;
        bytes32 ticketDigest;
        uint8 severity;
        bytes32 closedDigest;
        bytes32 closureSeal;
        bytes32 threadNote;
    }

    event QuoteRequested(
        uint256 indexed quoteId,
        address indexed requester,
        uint128 amount,
        uint16 tierBps
    );
    event QuoteLocked(
        uint256 indexed quoteId,
        address indexed requester,
        uint64 lockUntil
    );
    event QuoteThreadCommitted(
        uint256 indexed quoteId,
        uint256 indexed ticketId,
        address indexed requester,
        bytes32 threadDigest
    );
    event QuoteExpiryStaged(
        uint256 indexed quoteId,
        address indexed requester,
        bytes32 expiryNote
    );
    event QuoteExpirySealed(
        uint256 indexed quoteId,
        address indexed requester,
        bytes32 expirySeal
    );
    event QuoteExpired(uint256 indexed quoteId, address indexed requester);

    function requestQuote(
        uint128 amount,
        uint16 tierBps
    ) external returns (uint256 quoteId) {
        require(amount > 0, "ERR");
        require(tierBps <= 2500, "ERR");

        QuoteStorage storage qs = _quoteStorage();
        quoteId = ++qs.nextQuoteId;

        Quote storage q = qs.quotes[quoteId];
        q.requester = msg.sender;
        q.amount = amount;
        q.tierBps = tierBps;
        q.requestedAt = uint64(block.timestamp);

        qs.latestQuoteByUser[msg.sender] = quoteId;
        qs.quotePointsByUser[msg.sender] += amount / 1e12;

        emit QuoteRequested(quoteId, msg.sender, amount, tierBps);
    }

    function quotePreview(
        uint128 amount,
        uint16 tierBps
    ) external pure returns (uint256 fee, uint256 netAmount) {
        fee = (uint256(amount) * tierBps) / 10_000;
        netAmount = uint256(amount) - fee;
    }

    function lockQuote(
        uint256 quoteId,
        uint64 lockSeconds
    ) external returns (bool) {
        require(lockSeconds > 0 && lockSeconds <= 7 days, "ERR");

        QuoteStorage storage qs = _quoteStorage();
        Quote storage q = qs.quotes[quoteId];
        require(q.requester == msg.sender, "ERR");
        require(!q.expired, "ERR");
        require(!q.locked, "ERR");

        q.locked = true;
        q.lockUntil = uint64(block.timestamp + lockSeconds);
        qs.quotePointsByUser[msg.sender] += lockSeconds;

        emit QuoteLocked(quoteId, msg.sender, q.lockUntil);
        return true;
    }

    function commitQuoteThread(
        uint256 quoteId,
        uint256 ticketId,
        bytes32 threadNote,
        bytes32 closureSeal
    ) external returns (bool) {
        require(threadNote != bytes32(0), "ERR");

        QuoteStorage storage qs = _quoteStorage();
        OpsStorage storage os = _opsStorage();
        Quote storage q = qs.quotes[quoteId];
        require(q.requester == msg.sender, "ERR");
        require(q.locked, "ERR");
        require(!q.expired, "ERR");

        Ticket storage t = os.tickets[ticketId];
        require(t.opener == msg.sender, "ERR");
        require(t.closed, "ERR");
        bytes32 closedDigest = os.closedDigestByTicket[ticketId];
        if (closedDigest == bytes32(0)) {
            revert IErrors.TicketClosureNotStaged();
        }
        if (
            closureSeal == bytes32(0) ||
            os.closeSealByTicket[ticketId] != closureSeal
        ) {
            revert IErrors.TicketClosureSealMismatch();
        }
        QuoteThreadFrame memory frame = _loadQuoteThreadFrame(
            quoteId,
            ticketId,
            closureSeal,
            threadNote
        );
        bytes32 expectedThreadNote = _deriveQuoteThreadNote(
            msg.sender,
            quoteId,
            ticketId,
            frame
        );
        if (threadNote != expectedThreadNote) {
            revert IErrors.QuoteThreadMismatch();
        }
        bytes32 threadDigest = _deriveQuoteThreadDigest(
            msg.sender,
            quoteId,
            ticketId,
            frame
        );

        qs.threadStageByQuote[quoteId] = threadDigest;
        qs.quotePointsByUser[msg.sender] += uint256(threadDigest) & 0xff;

        emit QuoteThreadCommitted(quoteId, ticketId, msg.sender, threadDigest);
        return true;
    }

    function commitQuoteThread(
        uint256,
        uint256,
        bytes32
    ) external pure returns (bool) {
        revert IErrors.TicketClosureSealMismatch();
    }

    function _deriveQuoteThreadNote(
        address owner,
        uint256 quoteId,
        uint256 ticketId,
        QuoteThreadFrame memory frame
    ) internal view returns (bytes32) {
        bytes32 noteFlowDigest = _deriveQuoteThreadNoteFlowDigest(
            frame.amount,
            frame.tierBps,
            frame.closedDigest,
            frame.closureSeal
        );
        bytes32 scoreDigest = _deriveQuoteThreadScoreDigest(owner);

        return
            keccak256(
                abi.encodePacked(
                    "quote-thread-note",
                    owner,
                    quoteId,
                    ticketId,
                    noteFlowDigest,
                    scoreDigest
                )
            );
    }

    function _loadQuoteThreadFrame(
        uint256 quoteId,
        uint256 ticketId,
        bytes32 closureSeal,
        bytes32 threadNote
    ) internal view returns (QuoteThreadFrame memory frame) {
        QuoteStorage storage qs = _quoteStorage();
        OpsStorage storage os = _opsStorage();
        Quote storage q = qs.quotes[quoteId];
        Ticket storage t = os.tickets[ticketId];

        frame.amount = q.amount;
        frame.tierBps = q.tierBps;
        frame.ticketDigest = t.digest;
        frame.severity = t.severity;
        frame.closedDigest = os.closedDigestByTicket[ticketId];
        frame.closureSeal = closureSeal;
        frame.threadNote = threadNote;
    }

    function _deriveQuoteThreadDigest(
        address owner,
        uint256 quoteId,
        uint256 ticketId,
        QuoteThreadFrame memory frame
    ) internal view returns (bytes32) {
        bytes32 flowDigest = _deriveQuoteThreadFlowDigest(frame);
        bytes32 scoreDigest = _deriveQuoteThreadScoreDigest(owner);

        return
            keccak256(
                abi.encodePacked(
                    "quote-thread",
                    owner,
                    quoteId,
                    ticketId,
                    flowDigest,
                    scoreDigest,
                    frame.closureSeal,
                    frame.threadNote
                )
            );
    }

    function _deriveQuoteThreadNoteFlowDigest(
        uint128 amount,
        uint16 tierBps,
        bytes32 closedDigest,
        bytes32 closureSeal
    ) internal pure returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(amount, tierBps, closedDigest, closureSeal)
            );
    }

    function _deriveQuoteThreadFlowDigest(
        QuoteThreadFrame memory frame
    ) internal pure returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    frame.amount,
                    frame.tierBps,
                    frame.ticketDigest,
                    frame.closedDigest,
                    frame.closureSeal,
                    frame.severity
                )
            );
    }

    function _deriveQuoteThreadScoreDigest(
        address owner
    ) internal view returns (bytes32) {
        OpsStorage storage os = _opsStorage();
        QuoteStorage storage qs = _quoteStorage();
        return
            keccak256(
                abi.encodePacked(
                    os.opsScoreByUser[owner],
                    qs.quotePointsByUser[owner]
                )
            );
    }

    function stageQuoteExpiry(
        uint256 quoteId,
        bytes32 expiryNote
    ) external returns (bool) {
        require(expiryNote != bytes32(0), "ERR");

        QuoteStorage storage qs = _quoteStorage();
        Quote storage q = qs.quotes[quoteId];
        require(q.requester == msg.sender, "ERR");
        require(q.locked, "ERR");
        require(!q.expired, "ERR");
        if (qs.threadStageByQuote[quoteId] == bytes32(0)) {
            revert IErrors.QuoteThreadNotCommitted();
        }
        bytes32 expectedNote = keccak256(
            abi.encodePacked(
                "quote-expiry-note",
                msg.sender,
                quoteId,
                qs.threadStageByQuote[quoteId],
                q.amount,
                q.tierBps,
                qs.quotePointsByUser[msg.sender]
            )
        );
        if (expiryNote != expectedNote) {
            revert IErrors.QuoteExpiryNotStaged();
        }

        qs.expiryStageByQuote[quoteId] = keccak256(
            abi.encodePacked(
                msg.sender,
                quoteId,
                qs.threadStageByQuote[quoteId],
                expiryNote
            )
        );
        qs.quotePointsByUser[msg.sender] += uint256(expiryNote) & 0xff;

        emit QuoteExpiryStaged(quoteId, msg.sender, expiryNote);
        return true;
    }

    function sealQuoteExpiry(
        uint256 quoteId,
        bytes32 expirySealNote
    ) external returns (bool) {
        require(expirySealNote != bytes32(0), "ERR");

        QuoteStorage storage qs = _quoteStorage();
        Quote storage q = qs.quotes[quoteId];
        require(q.requester == msg.sender, "ERR");
        require(q.locked, "ERR");
        require(!q.expired, "ERR");
        if (qs.expiryStageByQuote[quoteId] == bytes32(0)) {
            revert IErrors.QuoteExpiryNotStaged();
        }

        bytes32 expectedSealNote = keccak256(
            abi.encodePacked(
                "quote-expiry-seal",
                msg.sender,
                quoteId,
                qs.threadStageByQuote[quoteId],
                qs.expiryStageByQuote[quoteId],
                q.amount,
                q.tierBps,
                qs.quotePointsByUser[msg.sender]
            )
        );
        if (expirySealNote != expectedSealNote) {
            revert IErrors.QuoteExpirySealMismatch();
        }

        qs.expirySealByQuote[quoteId] = keccak256(
            abi.encodePacked(
                "quote-expiry-seal-digest",
                msg.sender,
                quoteId,
                qs.expiryStageByQuote[quoteId],
                expirySealNote
            )
        );
        qs.quotePointsByUser[msg.sender] +=
            uint256(qs.expirySealByQuote[quoteId]) &
            0xff;

        emit QuoteExpirySealed(
            quoteId,
            msg.sender,
            qs.expirySealByQuote[quoteId]
        );
        return true;
    }

    function expireQuote(
        uint256 quoteId,
        bytes32 expirySeal
    ) external returns (bool) {
        QuoteStorage storage qs = _quoteStorage();
        Quote storage q = qs.quotes[quoteId];
        require(q.requester == msg.sender, "ERR");
        require(q.locked, "ERR");
        require(!q.expired, "ERR");
        if (qs.expiryStageByQuote[quoteId] == bytes32(0)) {
            revert IErrors.QuoteExpiryNotStaged();
        }
        if (
            expirySeal == bytes32(0) ||
            qs.expirySealByQuote[quoteId] == bytes32(0)
        ) {
            revert IErrors.QuoteExpirySealNotStaged();
        }
        if (qs.expirySealByQuote[quoteId] != expirySeal) {
            revert IErrors.QuoteExpirySealMismatch();
        }

        qs.expiredDigestByQuote[quoteId] = keccak256(
            abi.encodePacked(
                "quote-expired",
                msg.sender,
                quoteId,
                qs.threadStageByQuote[quoteId],
                qs.expiryStageByQuote[quoteId],
                expirySeal,
                q.amount,
                q.tierBps,
                qs.quotePointsByUser[msg.sender]
            )
        );
        q.expired = true;
        delete qs.expiryStageByQuote[quoteId];
        qs.quotePointsByUser[msg.sender] += uint256(q.tierBps) + 7;

        emit QuoteExpired(quoteId, msg.sender);
        return true;
    }

    function expireQuote(uint256) external pure returns (bool) {
        revert IErrors.QuoteExpirySealNotStaged();
    }

    function quoteInfo(
        uint256 quoteId
    )
        external
        view
        returns (
            address requester,
            uint128 amount,
            uint16 tierBps,
            uint64 requestedAt,
            uint64 lockUntil,
            bool locked,
            bool expired
        )
    {
        Quote storage q = _quoteStorage().quotes[quoteId];
        return (
            q.requester,
            q.amount,
            q.tierBps,
            q.requestedAt,
            q.lockUntil,
            q.locked,
            q.expired
        );
    }

    function latestQuoteOf(address user) external view returns (uint256) {
        return _quoteStorage().latestQuoteByUser[user];
    }

    function quotePointsOf(address user) external view returns (uint256) {
        return _quoteStorage().quotePointsByUser[user];
    }

    function expiryStageOf(uint256 quoteId) external view returns (bytes32) {
        return _quoteStorage().expiryStageByQuote[quoteId];
    }

    function threadStageOf(uint256 quoteId) external view returns (bytes32) {
        return _quoteStorage().threadStageByQuote[quoteId];
    }

    function _quoteStorage() internal pure returns (QuoteStorage storage qs) {
        bytes32 pos = FEE_QUOTE_STORE_POS;
        assembly {
            qs.slot := pos
        }
    }

    function _opsStorage() internal pure returns (OpsStorage storage os) {
        bytes32 pos = OPS_TICKET_STORE_POS;
        assembly {
            os.slot := pos
        }
    }
}
