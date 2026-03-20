// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {IErrors} from "../interfaces/IErrors.sol";

contract OpsTicketFacet {
    bytes32 constant OPS_TICKET_STORE_POS =
        0x1f66a53f4929f93508d79f0e26099516e4b98fe5106451f4b17b13a5ebbc0f17;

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

    event TicketOpened(
        uint256 indexed ticketId,
        address indexed opener,
        bytes32 digest,
        uint8 severity
    );
    event TicketAcknowledged(
        uint256 indexed ticketId,
        address indexed opener,
        bytes32 ackCode
    );
    event TicketClosureStaged(
        uint256 indexed ticketId,
        address indexed opener,
        bytes32 closureDigest
    );
    event TicketClosureSealed(
        uint256 indexed ticketId,
        address indexed opener,
        bytes32 closureSeal
    );
    event TicketClosed(uint256 indexed ticketId, address indexed opener);

    function openTicket(
        bytes32 digest,
        uint8 severity
    ) external returns (uint256 ticketId) {
        require(digest != bytes32(0), "ERR");
        require(severity <= 9, "ERR");

        OpsStorage storage os = _opsStorage();
        ticketId = ++os.nextTicketId;

        Ticket storage t = os.tickets[ticketId];
        t.opener = msg.sender;
        t.digest = digest;
        t.openedAt = uint64(block.timestamp);
        t.severity = severity;

        os.activeTicketByUser[msg.sender] = ticketId;
        os.opsScoreByUser[msg.sender] +=
            ((uint256(digest) ^ ticketId) & 0xffff) +
            severity;

        emit TicketOpened(ticketId, msg.sender, digest, severity);
    }

    function acknowledgeTicket(
        uint256 ticketId,
        bytes32 ackCode
    ) external returns (bool) {
        require(ackCode != bytes32(0), "ERR");

        OpsStorage storage os = _opsStorage();
        Ticket storage t = os.tickets[ticketId];
        require(t.opener == msg.sender, "ERR");
        require(!t.closed, "ERR");
        require(t.acknowledgedAt == 0, "ERR");

        t.acknowledgedAt = uint64(block.timestamp);
        os.opsScoreByUser[msg.sender] += uint256(ackCode) & 0xff;

        emit TicketAcknowledged(ticketId, msg.sender, ackCode);
        return true;
    }

    function stageTicketClosure(
        uint256 ticketId,
        bytes32 closeNote
    ) external returns (bool) {
        require(closeNote != bytes32(0), "ERR");

        OpsStorage storage os = _opsStorage();
        Ticket storage t = os.tickets[ticketId];
        require(t.opener == msg.sender, "ERR");
        require(!t.closed, "ERR");
        require(t.acknowledgedAt != 0, "ERR");

        bytes32 closureDigest = keccak256(
            abi.encodePacked(
                "ops-close",
                msg.sender,
                ticketId,
                t.digest,
                t.severity,
                os.opsScoreByUser[msg.sender],
                closeNote
            )
        );

        os.closeStageByTicket[ticketId] = closureDigest;
        os.opsScoreByUser[msg.sender] += uint256(closureDigest) & 0xff;

        emit TicketClosureStaged(ticketId, msg.sender, closureDigest);
        return true;
    }

    function sealTicketClosure(
        uint256 ticketId,
        bytes32 closeSealNote
    ) external returns (bytes32 closureSeal) {
        require(closeSealNote != bytes32(0), "ERR");

        OpsStorage storage os = _opsStorage();
        Ticket storage t = os.tickets[ticketId];
        require(t.opener == msg.sender, "ERR");
        require(!t.closed, "ERR");
        require(t.acknowledgedAt != 0, "ERR");

        bytes32 closureDigest = os.closeStageByTicket[ticketId];
        if (closureDigest == bytes32(0)) {
            revert IErrors.TicketClosureNotStaged();
        }

        bytes32 expectedSealNote = keccak256(
            abi.encodePacked(
                "ops-close-seal",
                msg.sender,
                ticketId,
                t.digest,
                t.severity,
                closureDigest,
                os.opsScoreByUser[msg.sender]
            )
        );
        if (closeSealNote != expectedSealNote) {
            revert IErrors.TicketClosureSealMismatch();
        }

        closureSeal = keccak256(
            abi.encodePacked(
                "ops-close-seal-digest",
                msg.sender,
                ticketId,
                closureDigest,
                closeSealNote
            )
        );
        os.closeSealByTicket[ticketId] = closureSeal;
        os.opsScoreByUser[msg.sender] += uint256(closureSeal) & 0xff;

        emit TicketClosureSealed(ticketId, msg.sender, closureSeal);
    }

    function closeTicket(
        uint256 ticketId,
        bytes32 closeSeal
    ) external returns (bool) {
        OpsStorage storage os = _opsStorage();
        Ticket storage t = os.tickets[ticketId];
        require(t.opener == msg.sender, "ERR");
        require(!t.closed, "ERR");
        require(t.acknowledgedAt != 0, "ERR");
        bytes32 closureDigest = os.closeStageByTicket[ticketId];
        if (closureDigest == bytes32(0)) {
            revert IErrors.TicketClosureNotStaged();
        }
        if (
            closeSeal == bytes32(0) ||
            os.closeSealByTicket[ticketId] == bytes32(0)
        ) {
            revert IErrors.TicketClosureSealNotStaged();
        }
        if (os.closeSealByTicket[ticketId] != closeSeal) {
            revert IErrors.TicketClosureSealMismatch();
        }

        t.closed = true;
        if (os.activeTicketByUser[msg.sender] == ticketId) {
            os.activeTicketByUser[msg.sender] = 0;
        }
        os.closedDigestByTicket[ticketId] = closureDigest;
        os.opsScoreByUser[msg.sender] += uint256(t.severity) + 1;
        delete os.closeStageByTicket[ticketId];

        emit TicketClosed(ticketId, msg.sender);
        return true;
    }

    function closeTicket(uint256) external pure returns (bool) {
        revert IErrors.TicketClosureSealNotStaged();
    }

    function ticketInfo(
        uint256 ticketId
    )
        external
        view
        returns (
            address opener,
            bytes32 digest,
            uint64 openedAt,
            uint64 acknowledgedAt,
            uint8 severity,
            bool closed
        )
    {
        Ticket storage t = _opsStorage().tickets[ticketId];
        return (
            t.opener,
            t.digest,
            t.openedAt,
            t.acknowledgedAt,
            t.severity,
            t.closed
        );
    }

    function activeTicketOf(address user) external view returns (uint256) {
        return _opsStorage().activeTicketByUser[user];
    }

    function opsScoreOf(address user) external view returns (uint256) {
        return _opsStorage().opsScoreByUser[user];
    }

    function _opsStorage() internal pure returns (OpsStorage storage os) {
        bytes32 pos = OPS_TICKET_STORE_POS;
        assembly {
            os.slot := pos
        }
    }
}
