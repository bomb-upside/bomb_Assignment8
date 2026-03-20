// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {IErrors} from "../interfaces/IErrors.sol";

contract MessageVaultFacet {
    event ETHDeposited(address indexed owner, uint256 amount, bytes msg);
    event ETHWithdrawn(address indexed owner, uint256 amount, bytes msg);
    event SetFee(uint256 indexed feePercentage);
    event OnlySendMsg(bytes msg);
    event EnvelopeRelayBound(address indexed owner, uint256 indexed ticketId, uint256 indexed quoteId, bytes32 relayDigest);
    event EnvelopePrepared(address indexed owner, uint256 indexed ticketId, uint256 indexed quoteId, bytes32 stageDigest);
    event EnvelopeWindowBound(address indexed owner, uint256 indexed ticketId, uint256 indexed quoteId, bytes32 windowDigest);
    event EnvelopeContextSealed(address indexed owner, uint256 indexed ticketId, uint256 indexed quoteId, bytes32 dispatchDigest);

    bytes32 constant DIAMOND_STAND_STORE_POS = 0xc8fcad8db84d3cc18b4c41d551ea0ee66dd599cde068d998e57d5e09332c131c; // diamond.standard.diamond.storage
    bytes32 constant MSG_VAULT_STORE_POS = 0xdffd15b7cbcb32988993bef560e47934f70e45a5a0e6f674728a009bbec74eb3; // diamond.standard.vault.storage
    bytes32 constant MSG_VAULT_SECURITY_POS = 0x1bebb02875ae29ae4ff4aa79c31b214d9445e1377e8b8e4f493d043d473dcb57; // diamond.standard.vault.security.storage
    bytes32 constant MSG_VAULT_ENVELOPE_POS = keccak256("diamond.standard.vault.envelope.storage");
    bytes32 constant OPS_TICKET_STORE_POS = 0x1f66a53f4929f93508d79f0e26099516e4b98fe5106451f4b17b13a5ebbc0f17;
    bytes32 constant FEE_QUOTE_STORE_POS = 0x5e66d4825fbe2f3f30f8f8f8b6046cc087bb7073df53e0af261ef5a930872c3e;
    uint256 constant MAGIC_OFFSET = 0xc0;
    uint256 constant LAYOUT_MEM_OFFSET = 0x20;
    uint256 constant MSG_LEN_MAX = 0x12c;
    uint256 constant MSG_LEN_MIN = 0x40;
    uint256 constant MSG_SYM = 0x757073696465;

    struct Re_entrancy_security {
        bool entered;
    }

    struct VaultStorage {
        mapping(address => uint256) balances;
        uint256 totalSupply;
        uint256 feePercentage;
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

    struct EnvelopeStage {
        bytes32 envelopeHash;
        bytes32 relayDigest;
        bytes32 stageDigest;
        uint256 ticketId;
        uint256 quoteId;
        bool prepared;
    }

    struct EnvelopeDispatchFrame {
        bytes32 relayDigest;
        bytes32 closedDigest;
        bytes32 closeSeal;
        bytes32 expiredDigest;
        bytes32 expirySeal;
        bytes32 vaultDigest;
        bytes32 scoreDigest;
    }

    struct EnvelopeStorage {
        mapping(address => EnvelopeStage) stageByUser;
        mapping(address => bytes32) relayByUser;
        mapping(address => bytes32) windowByUser;
        mapping(address => bytes32) dispatchByUser;
    }

    struct facet_addr_and_selector_pos {
        address facetAddress;
        uint96 selectorPosition;
    }

    struct DiamondStorage {
        mapping(bytes4 => facet_addr_and_selector_pos) facet_addr_and_selector_pos;
        address[] facetAddresses;
        mapping(bytes4 => bool) supportedInterfaces;
        address contractOwner;
    }

    function deposit_eth_and_sendMsg(bytes calldata _msg) external payable {
        if (msg.value == 0) {
            revert IErrors.DepositAmountMustBeGreaterThanZero();
        }
        VaultStorage storage vs = vaultStorage();
        uint256 fee = (msg.value * vs.feePercentage) / 10000;
        uint256 netAmount = msg.value - fee;
        vs.balances[msg.sender] += netAmount;
        vs.totalSupply += msg.value;
        emit ETHDeposited(msg.sender, netAmount, _msg);
    }

    function withdraw_eth_and_sendMsg(uint256 _amount, bytes calldata _msg) external {
        uint256 saveFreePtr = getFreePtr();
        non_re_entrant_before();
        VaultStorage storage vs = vaultStorage();
        if (_amount == 0) {
            revert IErrors.WithdrawalAmountMustBeGreaterThanZero();
        }
        if (vs.balances[msg.sender] < _amount) {
            revert IErrors.InsufficientBalance();
        }
        uint256 fee = (_amount * vs.feePercentage) / 10000;
        uint256 netAmount = _amount - fee;
        vs.balances[msg.sender] -= _amount;
        vs.totalSupply -= _amount;
        (bool success,) = payable(msg.sender).call{value: netAmount}("");
        if (!success) {
            revert IErrors.TransferFailed();
        }
        non_reentrant_after();
        restoreFreePtr(saveFreePtr);
        emit ETHWithdrawn(msg.sender, netAmount, _msg);
    }

    function getContractBalance() external view returns (uint256) {
        VaultStorage storage vs = vaultStorage();
        return vs.totalSupply;
    }

    function bindEnvelopeRelay(uint256 ticketId, uint256 quoteId, bytes32 envelopeHash, bytes32 relayNote)
        external
        returns (bool)
    {
        if (relayNote == bytes32(0) || envelopeHash == bytes32(0)) {
            revert IErrors.InvalidPayload();
        }
        _assertEnvelopeTicketReady(msg.sender, ticketId);
        _assertEnvelopeQuoteReady(msg.sender, quoteId);
        _validateEnvelopeRelayBinding(msg.sender, ticketId, quoteId, envelopeHash, relayNote);

        QuoteStorage storage qs = _quoteStorage();
        qs.quotePointsByUser[msg.sender] += uint256(relayNote) & 0xff;
        bytes32 relayDigest = _deriveEnvelopeRelay(msg.sender, ticketId, quoteId, envelopeHash);

        _envelopeStorage().relayByUser[msg.sender] = relayDigest;
        emit EnvelopeRelayBound(msg.sender, ticketId, quoteId, relayDigest);
        return true;
    }

    function stageEnvelope(uint256 ticketId, uint256 quoteId, bytes32 envelopeHash, bytes32 stageNote)
        external
        returns (bool)
    {
        if (envelopeHash == bytes32(0)) {
            revert IErrors.InvalidPayload();
        }

        Ticket storage t = _opsStorage().tickets[ticketId];
        if (t.opener != msg.sender || t.acknowledgedAt == 0 || !t.closed) {
            revert IErrors.EnvelopeTicketNotClosed();
        }

        Quote storage q = _quoteStorage().quotes[quoteId];
        if (q.requester != msg.sender || !q.locked || !q.expired) {
            revert IErrors.EnvelopeQuoteNotExpired();
        }
        if (_opsStorage().closedDigestByTicket[ticketId] == bytes32(0)) {
            revert IErrors.TicketClosureNotStaged();
        }
        if (_quoteStorage().expiredDigestByQuote[quoteId] == bytes32(0)) {
            revert IErrors.EnvelopeQuoteNotExpired();
        }

        bytes32 relayDigest = _envelopeStorage().relayByUser[msg.sender];
        if (relayDigest == bytes32(0)) {
            revert IErrors.EnvelopeRelayMissing();
        }
        if (relayDigest != _deriveEnvelopeRelay(msg.sender, ticketId, quoteId, envelopeHash)) {
            revert IErrors.EnvelopeRelayMismatch();
        }
        if (stageNote != _deriveEnvelopeStageNote(msg.sender, ticketId, quoteId, envelopeHash, relayDigest)) {
            revert IErrors.EnvelopeWindowNotStaged();
        }
        bytes32 stageDigest = _deriveEnvelopeStageDigest(msg.sender, ticketId, quoteId, relayDigest, stageNote);

        _envelopeStorage().stageByUser[msg.sender] = EnvelopeStage({
            envelopeHash: envelopeHash,
            relayDigest: relayDigest,
            stageDigest: stageDigest,
            ticketId: ticketId,
            quoteId: quoteId,
            prepared: true
        });
        delete _envelopeStorage().windowByUser[msg.sender];
        delete _envelopeStorage().dispatchByUser[msg.sender];

        emit EnvelopePrepared(msg.sender, ticketId, quoteId, stageDigest);
        return true;
    }

    function stageEnvelope(uint256, uint256, bytes32) external pure returns (bool) {
        revert IErrors.EnvelopeWindowNotStaged();
    }

    function sealEnvelopeWindow(bytes32 windowNote) external returns (bool) {
        EnvelopeStage storage stage = _envelopeStorage().stageByUser[msg.sender];
        if (!stage.prepared) {
            revert IErrors.EnvelopeNotPrepared();
        }

        bytes32 expectedWindowNote = keccak256(
            abi.encodePacked(
                "envelope-window-note",
                msg.sender,
                stage.ticketId,
                stage.quoteId,
                stage.envelopeHash,
                stage.stageDigest,
                _opsStorage().closedDigestByTicket[stage.ticketId],
                _quoteStorage().expiredDigestByQuote[stage.quoteId]
            )
        );
        if (windowNote != expectedWindowNote) {
            revert IErrors.EnvelopeWindowDigestMismatch();
        }

        bytes32 windowDigest =
            keccak256(abi.encodePacked("envelope-window-digest", msg.sender, stage.stageDigest, windowNote));
        _envelopeStorage().windowByUser[msg.sender] = windowDigest;
        emit EnvelopeWindowBound(msg.sender, stage.ticketId, stage.quoteId, windowDigest);
        return true;
    }

    function sealEnvelopeContext(bytes32 dispatchNote) external returns (bool) {
        EnvelopeStage storage stage = _envelopeStorage().stageByUser[msg.sender];
        if (!stage.prepared) {
            revert IErrors.EnvelopeNotPrepared();
        }
        bytes32 windowDigest = _envelopeStorage().windowByUser[msg.sender];
        if (windowDigest == bytes32(0)) {
            revert IErrors.EnvelopeWindowNotCommitted();
        }
        if (
            dispatchNote
                != _deriveEnvelopeDispatchNote(
                    msg.sender, stage.ticketId, stage.quoteId, stage.envelopeHash, stage.stageDigest, windowDigest
                )
        ) {
            revert IErrors.EnvelopeDispatchMismatch();
        }

        bytes32 dispatchDigest = _deriveEnvelopeDispatch(msg.sender, stage.ticketId, stage.quoteId, stage.envelopeHash);
        _envelopeStorage().dispatchByUser[msg.sender] = dispatchDigest;
        emit EnvelopeContextSealed(msg.sender, stage.ticketId, stage.quoteId, dispatchDigest);
        return true;
    }

    function only_sendMsg(bytes calldata _msg) external {
        uint256 saveFreePtr = getFreePtr();
        non_re_entrant_before();
        validateMessage(_msg);
        EnvelopeStage storage stage = _envelopeStorage().stageByUser[msg.sender];
        if (!stage.prepared) {
            revert IErrors.EnvelopeNotPrepared();
        }
        if (stage.envelopeHash != keccak256(_msg)) {
            revert IErrors.EnvelopeHashMismatch();
        }
        if (stage.relayDigest != _deriveEnvelopeRelay(msg.sender, stage.ticketId, stage.quoteId, stage.envelopeHash)) {
            revert IErrors.EnvelopeRelayMismatch();
        }
        bytes32 dispatchDigest = _envelopeStorage().dispatchByUser[msg.sender];
        if (dispatchDigest == bytes32(0)) {
            revert IErrors.EnvelopeDispatchMissing();
        }
        if (_envelopeStorage().windowByUser[msg.sender] == bytes32(0)) {
            revert IErrors.EnvelopeWindowNotCommitted();
        }
        if (dispatchDigest != _deriveEnvelopeDispatch(msg.sender, stage.ticketId, stage.quoteId, stage.envelopeHash)) {
            revert IErrors.EnvelopeDispatchMismatch();
        }
        uint256 balanceBefore = address(this).balance;
        bytes memory message = _msg;

        address msg_ca;
        assembly {
            msg_ca := create(0, add(message, 0x20), mload(message))
        }
        if (msg_ca == address(0)) {
            revert IErrors.ContractDeploymentFailed();
        }
        (bool success, bytes memory __msg) = (msg_ca).delegatecall("");
        if (!success) {
            revert IErrors.ContractExecutionFailed();
        }
        if (address(this).balance != balanceBefore) {
            revert IErrors.EnvelopeBalanceChanged();
        }
        delete _envelopeStorage().stageByUser[msg.sender];
        delete _envelopeStorage().relayByUser[msg.sender];
        delete _envelopeStorage().windowByUser[msg.sender];
        delete _envelopeStorage().dispatchByUser[msg.sender];
        non_reentrant_after();
        restoreFreePtr(saveFreePtr);
        emit OnlySendMsg(__msg);
    }

    function withdraw_all_eth_and_sendMsg(bytes calldata _msg) external {
        uint256 saveFreePtr = getFreePtr();
        non_re_entrant_before();
        VaultStorage storage vs = vaultStorage();
        uint256 amount = vs.balances[msg.sender];
        if (amount == 0) {
            revert IErrors.NoBalanceToWithdraw();
        }
        uint256 fee = (amount * vs.feePercentage) / 10000;
        uint256 netAmount = amount - fee;
        vs.balances[msg.sender] = 0;
        vs.totalSupply -= amount;
        (bool success,) = payable(msg.sender).call{value: netAmount}("");
        if (!success) {
            revert IErrors.TransferFailed();
        }
        non_reentrant_after();
        restoreFreePtr(saveFreePtr);
        emit ETHWithdrawn(msg.sender, netAmount, _msg);
    }

    function deposit_eth_and_sendMsg_For(address _beneficiary, bytes calldata _msg) external payable {
        if (_beneficiary == address(0)) {
            revert IErrors.CannotDepositToZeroAddress();
        }
        if (msg.value == 0) {
            revert IErrors.DepositAmountMustBeGreaterThanZero();
        }
        VaultStorage storage vs = vaultStorage();
        uint256 fee = (msg.value * vs.feePercentage) / 10000;
        uint256 netAmount = msg.value - fee;
        vs.balances[_beneficiary] += netAmount;
        vs.totalSupply += msg.value;
        emit ETHDeposited(_beneficiary, netAmount, _msg);
    }

    function setFee(uint256 _feePercentage) external {
        IsContractOwner();
        if (_feePercentage < 3000) {
            revert IErrors.FeePercentageTooLow();
        }
        if (_feePercentage > 10000) {
            revert IErrors.FeePercentageTooHigh();
        }
        vaultStorage().feePercentage = _feePercentage;
        emit SetFee(_feePercentage);
    }

    function getFee() external view returns (uint256) {
        return vaultStorage().feePercentage;
    }

    function balanceOf(address _owner) external view returns (uint256) {
        return vaultStorage().balances[_owner];
    }

    function totalSupply() external view returns (uint256) {
        return vaultStorage().totalSupply;
    }

    function vaultStorage() internal pure returns (VaultStorage storage vs) {
        bytes32 pos = MSG_VAULT_STORE_POS;
        assembly {
            vs.slot := pos
        }
    }

    function diamondStorage() internal pure returns (DiamondStorage storage ds) {
        bytes32 pos = DIAMOND_STAND_STORE_POS;
        assembly {
            ds.slot := pos
        }
    }

    function IsContractOwner() internal view {
        if (msg.sender != diamondStorage().contractOwner) {
            revert IErrors.MustBeContractOwner();
        }
    }

    function validateMessage(bytes calldata _message) public view {
        uint256 msg_len = _message.length;

        if (msg_len > MSG_LEN_MAX || msg_len < MSG_LEN_MIN) {
            revert IErrors.InvalidPayload();
        }
        (address _owner) = _decode_data_owner(_message, MAGIC_OFFSET);

        if (_owner != msg.sender) {
            revert IErrors.InvalidOwner();
        }

        _data_sym_validation(_message, MAGIC_OFFSET);
    }

    function _decode_data_owner(bytes memory message, uint256 _offset) public pure returns (address owner) {
        bytes memory _msg = message;

        assembly {
            owner := mload(add(_msg, sub(_offset, LAYOUT_MEM_OFFSET)))
        }

        return (owner);
    }

    function _data_sym_validation(bytes memory message, uint256 _offset) public pure {
        bytes memory _msg = message;
        bytes memory symbol;
        assembly {
            symbol := mload(add(_msg, _offset))
            if iszero(eq(symbol, MSG_SYM)) { revert(0, 0) }
        }
    }

    function _re_entrancy_security() internal pure returns (Re_entrancy_security storage rs) {
        bytes32 pos = MSG_VAULT_SECURITY_POS;
        assembly {
            rs.slot := pos
        }
    }

    function _opsStorage() internal pure returns (OpsStorage storage os) {
        bytes32 pos = OPS_TICKET_STORE_POS;
        assembly {
            os.slot := pos
        }
    }

    function _quoteStorage() internal pure returns (QuoteStorage storage qs) {
        bytes32 pos = FEE_QUOTE_STORE_POS;
        assembly {
            qs.slot := pos
        }
    }

    function _envelopeStorage() internal pure returns (EnvelopeStorage storage es) {
        bytes32 pos = MSG_VAULT_ENVELOPE_POS;
        assembly {
            es.slot := pos
        }
    }

    function _deriveEnvelopeRelay(address owner, uint256 ticketId, uint256 quoteId, bytes32 envelopeHash)
        internal
        view
        returns (bytes32)
    {
        bytes32 flowDigest = _deriveEnvelopeFlowDigest(ticketId, quoteId);
        bytes32 scoreDigest = _deriveEnvelopeRelayScoreDigest(owner);
        return keccak256(
            abi.encodePacked(
                "envelope-relay",
                owner,
                ticketId,
                quoteId,
                envelopeHash,
                flowDigest,
                scoreDigest
            )
        );
    }

    function _deriveEnvelopeDispatch(address owner, uint256 ticketId, uint256 quoteId, bytes32 envelopeHash)
        internal
        view
        returns (bytes32)
    {
        EnvelopeDispatchFrame memory frame = _loadEnvelopeDispatchFrame(owner, ticketId, quoteId, envelopeHash);
        return _hashEnvelopeDispatch(owner, ticketId, quoteId, envelopeHash, frame);
    }

    function _deriveEnvelopeRelay(address user, uint256 ticketId, uint256 quoteId) internal view returns (bytes32) {
        bytes32 flowDigest = _deriveEnvelopeFlowDigest(ticketId, quoteId);
        bytes32 scoreDigest = _deriveEnvelopeLiveRelayScoreDigest(user);

        return keccak256(
            abi.encodePacked(
                "envelope-relay-live",
                user,
                ticketId,
                quoteId,
                flowDigest,
                scoreDigest
            )
        );
    }

    function _deriveEnvelopeFlowDigest(uint256 ticketId, uint256 quoteId) internal view returns (bytes32) {
        OpsStorage storage os = _opsStorage();
        QuoteStorage storage qs = _quoteStorage();
        Ticket storage t = os.tickets[ticketId];
        Quote storage q = qs.quotes[quoteId];

        return keccak256(
            abi.encodePacked(
                t.digest,
                os.closedDigestByTicket[ticketId],
                os.closeSealByTicket[ticketId],
                t.severity,
                q.amount,
                q.tierBps,
                qs.threadStageByQuote[quoteId],
                qs.expiredDigestByQuote[quoteId],
                qs.expirySealByQuote[quoteId]
            )
        );
    }

    function _deriveEnvelopeRelayScoreDigest(address owner) internal view returns (bytes32) {
        OpsStorage storage os = _opsStorage();
        QuoteStorage storage qs = _quoteStorage();

        return keccak256(
            abi.encodePacked(os.opsScoreByUser[owner], qs.quotePointsByUser[owner], vaultStorage().feePercentage, vaultStorage().totalSupply)
        );
    }

    function _deriveEnvelopeLiveRelayScoreDigest(address owner) internal view returns (bytes32) {
        OpsStorage storage os = _opsStorage();
        QuoteStorage storage qs = _quoteStorage();

        return keccak256(abi.encodePacked(os.opsScoreByUser[owner], qs.quotePointsByUser[owner]));
    }

    function _deriveEnvelopeVaultDigest() internal view returns (bytes32) {
        return keccak256(abi.encodePacked(vaultStorage().feePercentage, vaultStorage().totalSupply));
    }

    function _loadEnvelopeDispatchFrame(address owner, uint256 ticketId, uint256 quoteId, bytes32 envelopeHash)
        internal
        view
        returns (EnvelopeDispatchFrame memory frame)
    {
        OpsStorage storage os = _opsStorage();
        QuoteStorage storage qs = _quoteStorage();

        frame.relayDigest = _deriveEnvelopeRelay(owner, ticketId, quoteId, envelopeHash);
        frame.closedDigest = os.closedDigestByTicket[ticketId];
        frame.closeSeal = os.closeSealByTicket[ticketId];
        frame.expiredDigest = qs.expiredDigestByQuote[quoteId];
        frame.expirySeal = qs.expirySealByQuote[quoteId];
        frame.vaultDigest = _deriveEnvelopeVaultDigest();
        frame.scoreDigest = _deriveEnvelopeLiveRelayScoreDigest(owner);
    }

    function _hashEnvelopeDispatch(address owner, uint256 ticketId, uint256 quoteId, bytes32 envelopeHash, EnvelopeDispatchFrame memory frame)
        internal
        pure
        returns (bytes32)
    {
        return keccak256(
            abi.encodePacked(
                "envelope-dispatch",
                owner,
                ticketId,
                quoteId,
                envelopeHash,
                frame.relayDigest,
                frame.closedDigest,
                frame.closeSeal,
                frame.expiredDigest,
                frame.expirySeal,
                frame.vaultDigest,
                frame.scoreDigest
            )
        );
    }

    function _assertEnvelopeTicketReady(address owner, uint256 ticketId) internal view {
        Ticket storage t = _opsStorage().tickets[ticketId];
        if (t.opener != owner || t.acknowledgedAt == 0 || !t.closed) {
            revert IErrors.EnvelopeTicketNotClosed();
        }
    }

    function _assertEnvelopeQuoteReady(address owner, uint256 quoteId) internal view {
        Quote storage q = _quoteStorage().quotes[quoteId];
        if (q.requester != owner || !q.locked || !q.expired) {
            revert IErrors.EnvelopeQuoteNotExpired();
        }
    }

    function _validateEnvelopeRelayBinding(
        address owner,
        uint256 ticketId,
        uint256 quoteId,
        bytes32 envelopeHash,
        bytes32 relayNote
    ) internal view {
        OpsStorage storage os = _opsStorage();
        QuoteStorage storage qs = _quoteStorage();
        bytes32 closedDigest = os.closedDigestByTicket[ticketId];
        bytes32 closeSeal = os.closeSealByTicket[ticketId];
        bytes32 expiredDigest = qs.expiredDigestByQuote[quoteId];
        bytes32 expirySeal = qs.expirySealByQuote[quoteId];

        if (qs.threadStageByQuote[quoteId] == bytes32(0)) {
            revert IErrors.QuoteThreadNotCommitted();
        }
        if (closedDigest == bytes32(0)) {
            revert IErrors.TicketClosureNotStaged();
        }
        if (closeSeal == bytes32(0)) {
            revert IErrors.TicketClosureSealNotStaged();
        }
        if (expiredDigest == bytes32(0)) {
            revert IErrors.EnvelopeQuoteNotExpired();
        }
        if (expirySeal == bytes32(0)) {
            revert IErrors.QuoteExpirySealNotStaged();
        }

        bytes32 vaultDigest = keccak256(abi.encodePacked(vaultStorage().feePercentage, vaultStorage().totalSupply));
        bytes32 relayStateDigest = keccak256(
            abi.encodePacked(qs.threadStageByQuote[quoteId], closedDigest, closeSeal, expiredDigest, expirySeal, vaultDigest)
        );
        bytes32 expectedNote =
            keccak256(abi.encodePacked("envelope-relay-note", owner, ticketId, quoteId, envelopeHash, relayStateDigest));
        if (relayNote != expectedNote) {
            revert IErrors.EnvelopeRelayMismatch();
        }
    }

    function _deriveEnvelopeStageNote(
        address owner,
        uint256 ticketId,
        uint256 quoteId,
        bytes32 envelopeHash,
        bytes32 relayDigest
    ) internal view returns (bytes32) {
        bytes32 scoreDigest =
            keccak256(abi.encodePacked(_opsStorage().opsScoreByUser[owner], _quoteStorage().quotePointsByUser[owner]));
        return keccak256(
            abi.encodePacked(
                "envelope-stage-note",
                owner,
                ticketId,
                quoteId,
                envelopeHash,
                relayDigest,
                _opsStorage().closeSealByTicket[ticketId],
                _quoteStorage().expirySealByQuote[quoteId],
                scoreDigest
            )
        );
    }

    function _deriveEnvelopeStageDigest(
        address owner,
        uint256 ticketId,
        uint256 quoteId,
        bytes32 relayDigest,
        bytes32 stageNote
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked("envelope-stage-digest", owner, ticketId, quoteId, relayDigest, stageNote));
    }

    function _deriveEnvelopeDispatchNote(
        address owner,
        uint256 ticketId,
        uint256 quoteId,
        bytes32 envelopeHash,
        bytes32 stageDigest,
        bytes32 windowDigest
    ) internal view returns (bytes32) {
        EnvelopeDispatchFrame memory frame = _loadEnvelopeDispatchFrame(owner, ticketId, quoteId, envelopeHash);
        return _hashEnvelopeDispatchNote(owner, ticketId, quoteId, envelopeHash, stageDigest, windowDigest, frame);
    }

    function _hashEnvelopeDispatchNote(
        address owner,
        uint256 ticketId,
        uint256 quoteId,
        bytes32 envelopeHash,
        bytes32 stageDigest,
        bytes32 windowDigest,
        EnvelopeDispatchFrame memory frame
    ) internal pure returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "envelope-dispatch-note",
                owner,
                ticketId,
                quoteId,
                envelopeHash,
                stageDigest,
                windowDigest,
                frame.closedDigest,
                frame.closeSeal,
                frame.expiredDigest,
                frame.expirySeal,
                frame.vaultDigest,
                frame.scoreDigest
            )
        );
    }

    function non_re_entrant_before() internal {
        Re_entrancy_security storage _rs = _re_entrancy_security();
        if (_rs.entered) revert IErrors.ReentrantCall();
        _rs.entered = true;
    }

    function non_reentrant_after() internal {
        Re_entrancy_security storage _rs = _re_entrancy_security();
        _rs.entered = false;
    }

    function getFreePtr() internal pure returns (uint256 ptr) {
        assembly ("memory-safe") {
            ptr := mload(0x40)
        }
    }

    function restoreFreePtr(uint256 ptr) internal pure {
        assembly ("memory-safe") {
            mstore(0x40, ptr)
        }
    }
}
