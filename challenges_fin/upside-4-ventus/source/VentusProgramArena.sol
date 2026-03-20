// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {BaseChallenge} from "./BaseChallenge.sol";
import {VentusToken} from "./VentusToken.sol";
import {VentusVault} from "./VentusVault.sol";
import {VentusRouter} from "./VentusRouter.sol";
import {VentusMaker} from "./VentusMaker.sol";

contract VentusProgramArena is BaseChallenge {
    error ProgramMissingControlFlow();
    error ProgramDecodeError(uint256 pc);
    error ProgramContainsUnknownOpcode(uint8 opcode);
    error ProgramMissingOpcode(uint8 opcode);
    error ProgramDeadlineTooSoon(uint40 deadline);
    error ProgramFeeTooLow(
        uint8 opcode,
        uint16 requiredMinBps,
        uint16 providedBps
    );
    error ProgramJumpTargetOutOfRange(uint16 target, uint256 programLength);
    error DraftStageRequired(uint8 expected, uint8 actual);
    error InvalidControlOpcode(uint8 opcode);
    error InvalidControlToken(address token);
    error ProgramHashMismatch(bytes32 expected, bytes32 actual);
    error ExecutionWindowAlreadyOpen(address learner);
    error ExecutionWindowNotOpen(address learner);
    error ExecutionCheckpointPending(address learner);
    error ExecutionCheckpointMissing(address learner);
    error InvalidExecutionOrder(uint256 expected, uint256 actual);
    error InvalidExecutionFills(uint256 fills);
    error InvalidCheckpointWitness(bytes32 expected, bytes32 actual);
    error ExecutionWindowNotFinalizable(uint256 checkpoints);
    error DraftWitnessMismatch(bytes32 expected, bytes32 actual);
    error DraftWitnessMissing(address learner);
    error ExecutionWindowArmMismatch(bytes32 expected, bytes32 actual);
    error ExecutionWindowArmMissing(address learner);
    error PreFinalizeWitnessMismatch(bytes32 expected, bytes32 actual);
    error PreFinalizeWitnessMissing(address learner);
    error ExecutionSealMismatch(bytes32 expected, bytes32 actual);
    error ExecutionSealUnavailable(address learner);
    error LegacyControlPathDisabled();
    error ControlSegmentCommitMismatch(bytes32 expected, bytes32 actual);
    error ExecutionSliceStageMissing(address learner);
    error ExecutionSliceStageMismatch(bytes32 expected, bytes32 actual);
    error ExecutionSliceNoteMismatch(bytes32 expected, bytes32 actual);

    string private constant _PROBLEM_NAME = "Ventus_VM_Path_Challenge";
    bytes32 private constant _PROBLEM_HASH =
        keccak256(abi.encodePacked(_PROBLEM_NAME));

    uint256 public constant LEARNER_INPUT_BUDGET = 12 ether;
    uint256 public constant REQUIRED_OUT_DELTA = 300 ether;
    uint256 public constant INITIAL_MAKER_OUT_BALANCE = 1_000_000 ether;
    uint256 public constant ORDER_OUT_LIMIT = 420 ether;
    uint256 public constant ORDER_IN_PER_FILL = 1 ether;
    uint256 public constant MIN_EXECUTION_CHECKPOINTS = 3;

    uint16 public constant MIN_FLAT_FEE_BPS = 1_000;
    uint16 public constant MIN_PROGRESSIVE_FEE_BPS = 600;
    uint16 public constant MIN_PROTOCOL_FEE_BPS = 1_000;

    uint8 private constant OP_SALT = 1;
    uint8 private constant OP_DEADLINE = 2;
    uint8 private constant OP_JUMP = 3;
    uint8 private constant OP_JUMP_IF_TOKEN_IN = 4;
    uint8 private constant OP_JUMP_IF_TOKEN_OUT = 5;
    uint8 private constant OP_XYC_SWAP = 16;
    uint8 private constant OP_FLAT_FEE = 32;
    uint8 private constant OP_PROGRESSIVE_FEE = 33;
    uint8 private constant OP_PROTOCOL_FEE = 34;

    uint8 private constant _M_DEADLINE = 0;
    uint8 private constant _M_SALT = 1;
    uint8 private constant _M_XYC = 2;
    uint8 private constant _M_FLAT = 3;
    uint8 private constant _M_PROGRESSIVE = 4;
    uint8 private constant _M_PROTOCOL = 5;

    uint8 private constant _DRAFT_NONE = 0;
    uint8 private constant _DRAFT_BEGUN = 1;
    uint8 private constant _DRAFT_CONTROL_OPCODE = 2;
    uint8 private constant _DRAFT_CONTROL_TOKEN = 3;
    uint8 private constant _DRAFT_CONTROL_TARGET = 4;
    uint8 private constant _DRAFT_CONTROL = 5;
    uint8 private constant _DRAFT_FLAT = 6;
    uint8 private constant _DRAFT_PROGRESSIVE = 7;
    uint8 private constant _DRAFT_PROTOCOL = 8;
    uint8 private constant _DRAFT_SALT = 9;
    uint8 private constant _DRAFT_SWAP = 10;
    uint8 private constant _DRAFT_COMMITTED = 11;

    struct ProgramDraft {
        bool active;
        bool committed;
        uint8 stage;
        uint40 deadline;
        uint8 controlOpcode;
        address controlToken;
        uint16 jumpTarget;
        uint16 flatFeeBps;
        uint16 progressiveFeeBps;
        uint16 protocolFeeBps;
        bytes8 saltValue;
        bool swapAppended;
        bytes32 trace;
    }

    struct ExecutionWindow {
        bool open;
        bool pendingCheckpoint;
        bool finalized;
        uint256 orderId;
        uint256 sliceCount;
        uint256 spentIn;
        uint256 receivedOut;
        uint256 pendingSpentIn;
        uint256 pendingOut;
        bytes32 checkpointAnchor;
    }

    VentusToken public immutable tokenIn;
    VentusToken public immutable tokenOut;
    VentusVault public immutable vault;
    VentusRouter public immutable router;
    VentusMaker public immutable makerActor;

    uint256 public immutable programmableOrderId;
    bytes32 public immutable programmableStrategyHash;

    mapping(address => uint256) public baselineInByLearner;
    mapping(address => uint256) public baselineOutByLearner;
    mapping(address => uint256) public budgetByLearner;
    mapping(address => bool) public programCommittedByLearner;
    mapping(address => bytes32) public programHashByLearner;
    mapping(address => bool) public draftAttestedByLearner;
    mapping(address => bytes32) public draftWitnessByLearner;
    mapping(address => bytes32) public executionWindowArmByLearner;
    mapping(address => bytes32) public preFinalizeWitnessByLearner;
    mapping(address => bytes32) public executionSealByLearner;
    mapping(address => bytes32) public executionSliceStageByLearner;

    mapping(address => uint256) public ventusNoiseCounter_31c9;
    mapping(address => bytes32) public ventusNoiseMark_31c9;

    mapping(address => ProgramDraft) private _draftByLearner;
    mapping(address => ExecutionWindow) private _executionByLearner;

    event LearnerBudgetFunded(address indexed learner, uint256 amount);
    event ProgramDraftBegan(
        address indexed learner,
        uint40 deadline,
        bytes32 trace
    );
    event ProgramDraftAdvanced(
        address indexed learner,
        uint8 indexed stage,
        bytes32 trace
    );
    event LearnerProgramCommitted(
        address indexed learner,
        bytes32 indexed programHash
    );
    event ProgramDraftAttested(
        address indexed learner,
        bytes32 indexed witness
    );
    event ExecutionWindowArmed(
        address indexed learner,
        bytes32 indexed witness
    );
    event ExecutionWindowOpened(
        address indexed learner,
        uint256 indexed orderId,
        bytes32 anchor
    );
    event ExecutionSliceExecuted(
        address indexed learner,
        uint256 indexed fills,
        uint256 amountIn,
        uint256 amountOut
    );
    event ExecutionCheckpointCommitted(
        address indexed learner,
        uint256 indexed sliceCount,
        bytes32 witness
    );
    event ExecutionWindowPrefinalized(
        address indexed learner,
        bytes32 indexed witness
    );
    event ExecutionWindowFinalized(
        address indexed learner,
        uint256 spentIn,
        uint256 receivedOut
    );
    event ExecutionWindowSealed(address indexed learner, bytes32 indexed seal);

    constructor() {
        tokenIn = new VentusToken("Ventus Input", "vIN", address(this));
        tokenOut = new VentusToken("Ventus Output", "vOUT", address(this));
        vault = new VentusVault();
        router = new VentusRouter(address(vault));
        makerActor = new VentusMaker(address(this));

        programmableStrategyHash = keccak256(
            abi.encodePacked("ventus-vm-programmable-strategy")
        );

        require(tokenIn.approve(address(router), type(uint256).max), "ERR");

        tokenOut.mint(address(makerActor), INITIAL_MAKER_OUT_BALANCE);
        _makerExec(
            address(tokenOut),
            abi.encodeWithSelector(
                VentusToken.approve.selector,
                address(router),
                type(uint256).max
            )
        );
        _makerExec(
            address(tokenOut),
            abi.encodeWithSelector(
                VentusToken.approve.selector,
                address(vault),
                type(uint256).max
            )
        );

        bytes memory defaultProgram = _defaultFeeProgram();
        programmableOrderId = _makerCreateOrder(
            address(tokenIn),
            address(tokenOut),
            ORDER_IN_PER_FILL,
            ORDER_OUT_LIMIT,
            programmableStrategyHash,
            true,
            true,
            40 ether,
            1_200 ether,
            defaultProgram
        );

        _makerExec(
            address(vault),
            abi.encodeWithSelector(
                VentusVault.ship.selector,
                address(router),
                programmableStrategyHash,
                address(tokenOut),
                ORDER_OUT_LIMIT
            )
        );
    }

    function problemName() public pure override returns (string memory) {
        return _PROBLEM_NAME;
    }

    function problemHash() public pure override returns (bytes32) {
        return _PROBLEM_HASH;
    }

    function challengeInfo()
        external
        view
        returns (
            address tokenInAddress,
            address tokenOutAddress,
            address routerAddress,
            address vaultAddress,
            address makerAddress,
            uint256 orderId,
            bytes32 strategyHash
        )
    {
        return (
            address(tokenIn),
            address(tokenOut),
            address(router),
            address(vault),
            address(makerActor),
            programmableOrderId,
            programmableStrategyHash
        );
    }

    function beginProgramDraft(uint40 deadline) external {
        address learner = _activeLearner();
        if (deadline <= block.timestamp + 5 minutes)
            revert ProgramDeadlineTooSoon(deadline);

        ProgramDraft storage draft = _draftByLearner[learner];
        draft.active = true;
        draft.committed = false;
        draft.stage = _DRAFT_BEGUN;
        draft.deadline = deadline;
        draft.controlOpcode = 0;
        draft.controlToken = address(0);
        draft.jumpTarget = 0;
        draft.flatFeeBps = 0;
        draft.progressiveFeeBps = 0;
        draft.protocolFeeBps = 0;
        draft.saltValue = bytes8(0);
        draft.swapAppended = false;
        draft.trace = keccak256(
            abi.encodePacked(
                learner,
                deadline,
                address(this),
                uint256(_DRAFT_BEGUN)
            )
        );

        emit ProgramDraftBegan(learner, deadline, draft.trace);
    }

    function stageControlOpcode(uint8 opcode) external {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        _requireDraftStage(draft, _DRAFT_BEGUN);

        draft.controlOpcode = opcode;
        _advanceDraftStage(
            draft,
            _DRAFT_CONTROL_OPCODE,
            abi.encodePacked(opcode)
        );

        emit ProgramDraftAdvanced(learner, draft.stage, draft.trace);
    }

    function stageControlToken(address token) external {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        _requireDraftStage(draft, _DRAFT_CONTROL_OPCODE);
        _validateControlSegment(draft.controlOpcode, token);

        draft.controlToken = token;
        _advanceDraftStage(
            draft,
            _DRAFT_CONTROL_TOKEN,
            abi.encodePacked(token)
        );

        emit ProgramDraftAdvanced(learner, draft.stage, draft.trace);
    }

    function stageControlTarget(uint16 jumpTarget) external {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        _requireDraftStage(draft, _DRAFT_CONTROL_TOKEN);

        draft.jumpTarget = jumpTarget;
        _advanceDraftStage(
            draft,
            _DRAFT_CONTROL_TARGET,
            abi.encodePacked(jumpTarget)
        );

        emit ProgramDraftAdvanced(learner, draft.stage, draft.trace);
    }

    function commitControlSegment(
        bytes32 controlNote
    ) external returns (bytes32 controlDigest) {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        _requireDraftStage(draft, _DRAFT_CONTROL_TARGET);
        _validateControlSegment(draft.controlOpcode, draft.controlToken);

        bytes32 expectedNote = _deriveControlSegmentNote(learner, draft);
        if (controlNote != expectedNote)
            revert ControlSegmentCommitMismatch(expectedNote, controlNote);

        controlDigest = _deriveControlSegmentDigest(learner, draft);
        _advanceDraftStage(
            draft,
            _DRAFT_CONTROL,
            abi.encodePacked(controlDigest, draft.jumpTarget)
        );

        emit ProgramDraftAdvanced(learner, draft.stage, draft.trace);
    }

    function appendControlSegment(uint8, address, uint16) external pure {
        revert LegacyControlPathDisabled();
    }

    function appendFlatFeeSegment(uint16 bps) external {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        _requireDraftStage(draft, _DRAFT_CONTROL);
        _validateDraftFee(OP_FLAT_FEE, bps, MIN_FLAT_FEE_BPS);

        draft.flatFeeBps = bps;
        _advanceDraftStage(
            draft,
            _DRAFT_FLAT,
            abi.encodePacked(OP_FLAT_FEE, bps)
        );

        emit ProgramDraftAdvanced(learner, draft.stage, draft.trace);
    }

    function appendProgressiveFeeSegment(uint16 bps) external {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        _requireDraftStage(draft, _DRAFT_FLAT);
        _validateDraftFee(OP_PROGRESSIVE_FEE, bps, MIN_PROGRESSIVE_FEE_BPS);

        draft.progressiveFeeBps = bps;
        _advanceDraftStage(
            draft,
            _DRAFT_PROGRESSIVE,
            abi.encodePacked(OP_PROGRESSIVE_FEE, bps)
        );

        emit ProgramDraftAdvanced(learner, draft.stage, draft.trace);
    }

    function appendProtocolFeeSegment(uint16 bps) external {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        _requireDraftStage(draft, _DRAFT_PROGRESSIVE);
        _validateDraftFee(OP_PROTOCOL_FEE, bps, MIN_PROTOCOL_FEE_BPS);

        draft.protocolFeeBps = bps;
        _advanceDraftStage(
            draft,
            _DRAFT_PROTOCOL,
            abi.encodePacked(OP_PROTOCOL_FEE, bps)
        );

        emit ProgramDraftAdvanced(learner, draft.stage, draft.trace);
    }

    function appendSaltSegment(bytes8 saltValue) external {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        _requireDraftStage(draft, _DRAFT_PROTOCOL);

        draft.saltValue = saltValue;
        _advanceDraftStage(
            draft,
            _DRAFT_SALT,
            abi.encodePacked(OP_SALT, saltValue)
        );

        emit ProgramDraftAdvanced(learner, draft.stage, draft.trace);
    }

    function appendSwapSegment() external {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        _requireDraftStage(draft, _DRAFT_SALT);

        draft.swapAppended = true;
        _advanceDraftStage(draft, _DRAFT_SWAP, abi.encodePacked(OP_XYC_SWAP));

        emit ProgramDraftAdvanced(learner, draft.stage, draft.trace);
    }

    function commitProgramDraft() external returns (bytes32 programHash) {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        _requireDraftStage(draft, _DRAFT_SWAP);

        bytes memory program = _assembleProgram(draft);
        _validateProgram(program, address(tokenIn), address(tokenOut));
        _makerExec(
            address(router),
            abi.encodeWithSelector(
                VentusRouter.setOrderProgram.selector,
                programmableOrderId,
                program
            )
        );

        programHash = keccak256(program);
        draft.active = false;
        draft.committed = true;
        draft.stage = _DRAFT_COMMITTED;
        draft.trace = keccak256(
            abi.encodePacked(draft.trace, programHash, learner)
        );

        programCommittedByLearner[learner] = true;
        programHashByLearner[learner] = programHash;

        emit LearnerProgramCommitted(learner, programHash);
    }

    function attestProgramDraft(
        bytes32 witness
    ) external returns (bytes32 expectedWitness) {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        if (
            draft.stage != _DRAFT_COMMITTED ||
            !programCommittedByLearner[learner]
        ) {
            revert DraftStageRequired(_DRAFT_COMMITTED, draft.stage);
        }

        expectedWitness = _deriveDraftWitness(learner);
        if (witness != expectedWitness)
            revert DraftWitnessMismatch(expectedWitness, witness);

        draftAttestedByLearner[learner] = true;
        draftWitnessByLearner[learner] = witness;
        emit ProgramDraftAttested(learner, witness);
    }

    function armExecutionWindow(
        bytes32 witness
    ) external returns (bytes32 expectedWitness) {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        if (
            draft.stage != _DRAFT_COMMITTED ||
            !programCommittedByLearner[learner]
        ) {
            revert DraftStageRequired(_DRAFT_COMMITTED, draft.stage);
        }
        if (!draftAttestedByLearner[learner])
            revert DraftWitnessMissing(learner);

        expectedWitness = _deriveExecutionWindowArm(learner);
        if (witness != expectedWitness)
            revert ExecutionWindowArmMismatch(expectedWitness, witness);

        executionWindowArmByLearner[learner] = witness;
        emit ExecutionWindowArmed(learner, witness);
    }

    function openExecutionWindow(uint256 orderId) external {
        address learner = _activeLearner();
        ProgramDraft storage draft = _draftByLearner[learner];
        if (
            draft.stage != _DRAFT_COMMITTED ||
            !programCommittedByLearner[learner]
        ) {
            revert DraftStageRequired(_DRAFT_COMMITTED, draft.stage);
        }
        if (!draftAttestedByLearner[learner])
            revert DraftWitnessMissing(learner);
        if (executionWindowArmByLearner[learner] == bytes32(0))
            revert ExecutionWindowArmMissing(learner);
        bytes32 expectedArm = _deriveExecutionWindowArm(learner);
        if (executionWindowArmByLearner[learner] != expectedArm) {
            revert ExecutionWindowArmMismatch(
                expectedArm,
                executionWindowArmByLearner[learner]
            );
        }
        if (orderId != programmableOrderId)
            revert InvalidExecutionOrder(programmableOrderId, orderId);
        if (
            router.programHashByOrder(orderId) != programHashByLearner[learner]
        ) {
            revert ProgramHashMismatch(
                programHashByLearner[learner],
                router.programHashByOrder(orderId)
            );
        }

        ExecutionWindow storage window = _executionByLearner[learner];
        if (window.open) revert ExecutionWindowAlreadyOpen(learner);

        window.open = true;
        window.pendingCheckpoint = false;
        window.finalized = false;
        window.orderId = orderId;
        window.sliceCount = 0;
        window.spentIn = 0;
        window.receivedOut = 0;
        window.pendingSpentIn = 0;
        window.pendingOut = 0;
        window.checkpointAnchor = keccak256(
            abi.encodePacked(
                learner,
                orderId,
                programHashByLearner[learner],
                baselineInByLearner[learner],
                baselineOutByLearner[learner]
            )
        );

        emit ExecutionWindowOpened(learner, orderId, window.checkpointAnchor);
    }

    function executeExecutionSlice(
        uint256 fills
    ) external returns (uint256 amountIn, uint256 amountOut) {
        address learner = _activeLearner();
        ExecutionWindow storage window = _executionByLearner[learner];
        _requireExecutionWindowOpen(learner, window);
        if (window.pendingCheckpoint)
            revert ExecutionCheckpointPending(learner);
        if (fills == 0) revert InvalidExecutionFills(fills);
        bytes32 expectedStage = _deriveExecutionSliceStage(
            learner,
            window,
            fills
        );
        bytes32 stagedExecutionSlice = executionSliceStageByLearner[learner];
        if (stagedExecutionSlice == bytes32(0))
            revert ExecutionSliceStageMissing(learner);
        if (stagedExecutionSlice != expectedStage)
            revert ExecutionSliceStageMismatch(
                expectedStage,
                stagedExecutionSlice
            );

        amountIn = fills * ORDER_IN_PER_FILL;
        if (window.spentIn + amountIn > LEARNER_INPUT_BUDGET)
            revert InvalidExecutionFills(fills);

        require(tokenIn.transferFrom(learner, address(this), amountIn), "ERR");
        (amountIn, amountOut) = router.swap(window.orderId, fills);

        delete executionSliceStageByLearner[learner];
        window.pendingCheckpoint = true;
        window.pendingSpentIn = amountIn;
        window.pendingOut = amountOut;

        emit ExecutionSliceExecuted(learner, fills, amountIn, amountOut);
    }

    function stageExecutionSlice(
        uint256 fills,
        bytes32 note
    ) external returns (bytes32 stageDigest) {
        address learner = _activeLearner();
        ExecutionWindow storage window = _executionByLearner[learner];
        _requireExecutionWindowOpen(learner, window);
        if (window.pendingCheckpoint)
            revert ExecutionCheckpointPending(learner);
        if (fills == 0) revert InvalidExecutionFills(fills);

        bytes32 expectedNote = _deriveExecutionSliceNote(
            learner,
            window,
            fills
        );
        if (note != expectedNote)
            revert ExecutionSliceNoteMismatch(expectedNote, note);

        stageDigest = _deriveExecutionSliceStage(learner, window, fills);
        executionSliceStageByLearner[learner] = stageDigest;
    }

    function executionCheckpointHint()
        external
        view
        returns (
            bytes32 hint,
            bool pending,
            uint256 sliceCount,
            uint256 spentIn,
            uint256 receivedOut
        )
    {
        address learner = tx.origin;
        ExecutionWindow storage window = _executionByLearner[learner];
        pending = window.pendingCheckpoint;
        hint = bytes32(0);
        sliceCount = window.sliceCount + (pending ? 1 : 0);
        spentIn = window.spentIn;
        receivedOut = window.receivedOut;
    }

    function executionCheckpointContext()
        external
        view
        returns (
            bool pending,
            uint256 nextSliceCount,
            uint256 spentIn,
            uint256 receivedOut,
            bytes32 checkpointAnchor
        )
    {
        address learner = tx.origin;
        ExecutionWindow storage window = _executionByLearner[learner];
        pending = window.pendingCheckpoint;
        nextSliceCount = window.sliceCount + 1;
        spentIn = window.spentIn;
        receivedOut = window.receivedOut;
        checkpointAnchor = window.checkpointAnchor;
    }

    function checkpointExecution(bytes32 witness) external {
        address learner = _activeLearner();
        ExecutionWindow storage window = _executionByLearner[learner];
        _requireExecutionWindowOpen(learner, window);
        if (!window.pendingCheckpoint)
            revert ExecutionCheckpointMissing(learner);

        bytes32 expected = _deriveCheckpointWitness(learner, window);
        if (witness != expected)
            revert InvalidCheckpointWitness(expected, witness);

        window.spentIn += window.pendingSpentIn;
        window.receivedOut += window.pendingOut;
        window.sliceCount += 1;
        window.checkpointAnchor = keccak256(
            abi.encodePacked(
                window.checkpointAnchor,
                witness,
                window.sliceCount,
                window.spentIn,
                window.receivedOut
            )
        );
        window.pendingCheckpoint = false;
        window.pendingSpentIn = 0;
        window.pendingOut = 0;

        emit ExecutionCheckpointCommitted(learner, window.sliceCount, witness);
    }

    function preFinalizeExecutionWindow(
        bytes32 witness
    ) external returns (bytes32 expectedWitness) {
        address learner = _activeLearner();
        ExecutionWindow storage window = _executionByLearner[learner];
        _requireExecutionWindowOpen(learner, window);
        if (window.pendingCheckpoint)
            revert ExecutionCheckpointPending(learner);
        if (window.sliceCount < MIN_EXECUTION_CHECKPOINTS) {
            revert ExecutionWindowNotFinalizable(window.sliceCount);
        }

        expectedWitness = _derivePreFinalizeWitness(learner, window);
        if (witness != expectedWitness)
            revert PreFinalizeWitnessMismatch(expectedWitness, witness);

        preFinalizeWitnessByLearner[learner] = witness;
        emit ExecutionWindowPrefinalized(learner, witness);
    }

    function finalizeExecutionWindow() external {
        address learner = _activeLearner();
        ExecutionWindow storage window = _executionByLearner[learner];
        _requireExecutionWindowOpen(learner, window);
        if (window.pendingCheckpoint)
            revert ExecutionCheckpointPending(learner);
        if (window.sliceCount < MIN_EXECUTION_CHECKPOINTS) {
            revert ExecutionWindowNotFinalizable(window.sliceCount);
        }
        if (preFinalizeWitnessByLearner[learner] == bytes32(0))
            revert PreFinalizeWitnessMissing(learner);
        bytes32 expectedPreFinalize = _derivePreFinalizeWitness(
            learner,
            window
        );
        if (preFinalizeWitnessByLearner[learner] != expectedPreFinalize) {
            revert PreFinalizeWitnessMismatch(
                expectedPreFinalize,
                preFinalizeWitnessByLearner[learner]
            );
        }

        window.open = false;
        window.finalized = true;
        require(tokenOut.transfer(learner, window.receivedOut), "ERR");

        emit ExecutionWindowFinalized(
            learner,
            window.spentIn,
            window.receivedOut
        );
    }

    function sealExecutionWindow(
        bytes32 witness
    ) external returns (bytes32 expectedWitness) {
        address learner = _activeLearner();
        ExecutionWindow storage window = _executionByLearner[learner];
        if (!window.finalized || window.open || window.pendingCheckpoint) {
            revert ExecutionSealUnavailable(learner);
        }

        expectedWitness = _deriveExecutionSeal(learner, window);
        if (witness != expectedWitness)
            revert ExecutionSealMismatch(expectedWitness, witness);

        executionSealByLearner[learner] = witness;
        emit ExecutionWindowSealed(learner, witness);
    }

    function _init(address learner, bytes32) internal override {
        tokenIn.mint(learner, LEARNER_INPUT_BUDGET);
        budgetByLearner[learner] = LEARNER_INPUT_BUDGET;
        baselineInByLearner[learner] = LEARNER_INPUT_BUDGET;
        baselineOutByLearner[learner] = tokenOut.balanceOf(learner);
        emit LearnerBudgetFunded(learner, LEARNER_INPUT_BUDGET);
    }

    function _verify(
        address learner,
        bytes32
    ) internal view override returns (bool) {
        return
            _verifyA(learner) &&
            _verifyB(learner) &&
            _verifyC() &&
            _verifyD(learner) &&
            _verifyE() &&
            _verifyF(learner) &&
            _verifyG(learner) &&
            _verifyH(learner) &&
            _verifyI(learner);
    }

    function _verifyA(address learner) internal view returns (bool) {
        uint256 gainedOut = tokenOut.balanceOf(learner) -
            baselineOutByLearner[learner];
        return gainedOut >= REQUIRED_OUT_DELTA;
    }

    function _verifyB(address learner) internal view returns (bool) {
        ProgramDraft storage draft = _draftByLearner[learner];
        if (
            !programCommittedByLearner[learner] ||
            draft.stage != _DRAFT_COMMITTED
        ) return false;
        return
            router.programHashByOrder(programmableOrderId) ==
            programHashByLearner[learner];
    }

    function _verifyC() internal view returns (bool) {
        return
            router.filledOutByOrder(programmableOrderId) >= REQUIRED_OUT_DELTA;
    }

    function _verifyD(address learner) internal view returns (bool) {
        uint256 currentIn = tokenIn.balanceOf(learner);
        uint256 baselineIn = baselineInByLearner[learner];
        if (currentIn > baselineIn) return false;
        uint256 spent = baselineIn - currentIn;
        return spent >= 10 ether && spent <= LEARNER_INPUT_BUDGET;
    }

    function _verifyE() internal view returns (bool) {
        return
            tokenOut.balanceOf(address(makerActor)) <=
            INITIAL_MAKER_OUT_BALANCE - REQUIRED_OUT_DELTA;
    }

    function _verifyF(address learner) internal view returns (bool) {
        ExecutionWindow storage window = _executionByLearner[learner];
        return
            window.finalized &&
            !window.open &&
            !window.pendingCheckpoint &&
            window.orderId == programmableOrderId;
    }

    function _verifyG(address learner) internal view returns (bool) {
        ExecutionWindow storage window = _executionByLearner[learner];
        return
            window.sliceCount >= MIN_EXECUTION_CHECKPOINTS &&
            window.receivedOut >= REQUIRED_OUT_DELTA &&
            window.spentIn >= 10 ether &&
            window.spentIn <= LEARNER_INPUT_BUDGET;
    }

    function _verifyH(address learner) internal view returns (bool) {
        if (!draftAttestedByLearner[learner]) return false;
        if (draftWitnessByLearner[learner] != _deriveDraftWitness(learner))
            return false;

        ExecutionWindow storage window = _executionByLearner[learner];
        return
            executionSealByLearner[learner] ==
            _deriveExecutionSeal(learner, window);
    }

    function _verifyI(address learner) internal view returns (bool) {
        ExecutionWindow storage window = _executionByLearner[learner];
        return
            executionWindowArmByLearner[learner] ==
            _deriveExecutionWindowArm(learner) &&
            preFinalizeWitnessByLearner[learner] ==
            _derivePreFinalizeWitness(learner, window);
    }

    function _currentLearner() internal view returns (address learner) {
        learner = tx.origin;
    }

    function _activeLearner() internal view returns (address learner) {
        learner = _currentLearner();
        if (!registeredByLearner[learner]) revert LearnerNotRegistered(learner);
        _requireInitialized(learner);
    }

    function _requireDraftStage(
        ProgramDraft storage draft,
        uint8 expectedStage
    ) internal view {
        if (!draft.active || draft.stage != expectedStage)
            revert DraftStageRequired(expectedStage, draft.stage);
    }

    function _advanceDraftStage(
        ProgramDraft storage draft,
        uint8 nextStage,
        bytes memory payload
    ) internal {
        draft.stage = nextStage;
        draft.trace = keccak256(
            abi.encodePacked(draft.trace, payload, nextStage)
        );
    }

    function _validateControlSegment(
        uint8 opcode,
        address token
    ) internal view {
        if (opcode == OP_JUMP) {
            if (token != address(0)) revert InvalidControlToken(token);
            return;
        }
        if (opcode == OP_JUMP_IF_TOKEN_IN || opcode == OP_JUMP_IF_TOKEN_OUT) {
            if (token != address(tokenIn) && token != address(tokenOut))
                revert InvalidControlToken(token);
            return;
        }
        revert InvalidControlOpcode(opcode);
    }

    function _validateDraftFee(
        uint8 opcode,
        uint16 bps,
        uint16 minimum
    ) internal pure {
        if (bps < minimum) revert ProgramFeeTooLow(opcode, minimum, bps);
    }

    function _assembleProgram(
        ProgramDraft storage draft
    ) internal view returns (bytes memory) {
        return
            abi.encodePacked(
                bytes1(OP_DEADLINE),
                bytes1(uint8(5)),
                bytes5(draft.deadline),
                _encodeControlSegment(draft),
                bytes1(OP_FLAT_FEE),
                bytes1(uint8(2)),
                bytes2(draft.flatFeeBps),
                bytes1(OP_PROGRESSIVE_FEE),
                bytes1(uint8(2)),
                bytes2(draft.progressiveFeeBps),
                bytes1(OP_PROTOCOL_FEE),
                bytes1(uint8(2)),
                bytes2(draft.protocolFeeBps),
                bytes1(OP_SALT),
                bytes1(uint8(8)),
                draft.saltValue,
                bytes1(OP_XYC_SWAP),
                bytes1(uint8(0))
            );
    }

    function _encodeControlSegment(
        ProgramDraft storage draft
    ) internal view returns (bytes memory) {
        if (draft.controlOpcode == OP_JUMP) {
            return
                abi.encodePacked(
                    bytes1(OP_JUMP),
                    bytes1(uint8(2)),
                    bytes2(draft.jumpTarget)
                );
        }

        return
            abi.encodePacked(
                bytes1(draft.controlOpcode),
                bytes1(uint8(22)),
                bytes20(draft.controlToken),
                bytes2(draft.jumpTarget)
            );
    }

    function _requireExecutionWindowOpen(
        address learner,
        ExecutionWindow storage window
    ) internal view {
        if (!window.open) revert ExecutionWindowNotOpen(learner);
    }

    function _deriveCheckpointWitness(
        address learner,
        ExecutionWindow storage window
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    learner,
                    window.orderId,
                    window.checkpointAnchor,
                    window.sliceCount + 1,
                    window.spentIn + window.pendingSpentIn,
                    window.receivedOut + window.pendingOut,
                    programHashByLearner[learner]
                )
            );
    }

    function _deriveDraftWitness(
        address learner
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    learner,
                    address(this),
                    programmableOrderId,
                    programHashByLearner[learner],
                    baselineInByLearner[learner],
                    baselineOutByLearner[learner],
                    budgetByLearner[learner],
                    problemHash()
                )
            );
    }

    function _deriveControlSegmentNote(
        address learner,
        ProgramDraft storage draft
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    learner,
                    address(this),
                    draft.deadline,
                    draft.trace,
                    draft.controlOpcode,
                    draft.controlToken,
                    draft.jumpTarget,
                    baselineInByLearner[learner],
                    budgetByLearner[learner],
                    problemHash()
                )
            );
    }

    function _deriveControlSegmentDigest(
        address learner,
        ProgramDraft storage draft
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    learner,
                    address(this),
                    draft.deadline,
                    draft.trace,
                    draft.controlOpcode,
                    draft.controlToken,
                    draft.jumpTarget,
                    baselineOutByLearner[learner],
                    budgetByLearner[learner],
                    problemHash()
                )
            );
    }

    function _deriveExecutionWindowArm(
        address learner
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    learner,
                    address(this),
                    programmableOrderId,
                    programHashByLearner[learner],
                    draftWitnessByLearner[learner],
                    baselineInByLearner[learner],
                    baselineOutByLearner[learner],
                    budgetByLearner[learner],
                    problemHash()
                )
            );
    }

    function _deriveExecutionSliceNote(
        address learner,
        ExecutionWindow storage window,
        uint256 fills
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    learner,
                    address(this),
                    window.orderId,
                    window.checkpointAnchor,
                    window.sliceCount + 1,
                    fills,
                    programHashByLearner[learner],
                    draftWitnessByLearner[learner]
                )
            );
    }

    function _deriveExecutionSliceStage(
        address learner,
        ExecutionWindow storage window,
        uint256 fills
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    learner,
                    address(this),
                    window.orderId,
                    window.checkpointAnchor,
                    window.sliceCount + 1,
                    fills,
                    baselineInByLearner[learner],
                    budgetByLearner[learner],
                    programHashByLearner[learner]
                )
            );
    }

    function _deriveExecutionSeal(
        address learner,
        ExecutionWindow storage window
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    learner,
                    address(this),
                    window.orderId,
                    window.checkpointAnchor,
                    window.sliceCount,
                    window.spentIn,
                    window.receivedOut,
                    programHashByLearner[learner]
                )
            );
    }

    function _derivePreFinalizeWitness(
        address learner,
        ExecutionWindow storage window
    ) internal view returns (bytes32) {
        return
            keccak256(
                abi.encodePacked(
                    learner,
                    address(this),
                    window.orderId,
                    window.checkpointAnchor,
                    window.sliceCount,
                    window.spentIn,
                    window.receivedOut,
                    programHashByLearner[learner]
                )
            );
    }

    function _defaultFeeProgram() internal view returns (bytes memory) {
        return
            abi.encodePacked(
                bytes1(OP_DEADLINE),
                bytes1(uint8(5)),
                bytes5(uint40(block.timestamp + 365 days)),
                bytes1(OP_XYC_SWAP),
                bytes1(uint8(0)),
                bytes1(OP_FLAT_FEE),
                bytes1(uint8(2)),
                bytes2(uint16(1_600)),
                bytes1(OP_PROGRESSIVE_FEE),
                bytes1(uint8(2)),
                bytes2(uint16(900)),
                bytes1(OP_PROTOCOL_FEE),
                bytes1(uint8(2)),
                bytes2(uint16(1_200)),
                bytes1(OP_SALT),
                bytes1(uint8(8)),
                bytes8(uint64(0xfeed_cafe_2026_0304))
            );
    }

    function _validateProgram(
        bytes memory program,
        address tokenInAddress,
        address tokenOutAddress
    ) internal view {
        uint256 mask;
        bool hasControl;
        uint256 pc;
        uint256 programLength = program.length;

        while (pc < programLength) {
            if (pc + 2 > programLength) revert ProgramDecodeError(pc);

            uint8 opcode = uint8(program[pc]);
            uint8 argsLength = uint8(program[pc + 1]);
            uint256 argsStart = pc + 2;
            uint256 nextPC = argsStart + argsLength;
            if (nextPC > programLength) revert ProgramDecodeError(pc);

            if (opcode == OP_SALT) {
                mask |= (uint256(1) << _M_SALT);
            } else if (opcode == OP_DEADLINE) {
                if (argsLength != 5) revert ProgramDecodeError(pc);
                uint40 deadline = _readU40(program, argsStart);
                if (deadline <= block.timestamp + 5 minutes)
                    revert ProgramDeadlineTooSoon(deadline);
                mask |= (uint256(1) << _M_DEADLINE);
            } else if (opcode == OP_JUMP) {
                if (argsLength != 2) revert ProgramDecodeError(pc);
                uint16 target = _readU16(program, argsStart);
                if (target >= programLength)
                    revert ProgramJumpTargetOutOfRange(target, programLength);
                hasControl = true;
            } else if (opcode == OP_JUMP_IF_TOKEN_IN) {
                if (argsLength != 22) revert ProgramDecodeError(pc);
                address token = _readAddress(program, argsStart);
                uint16 target = _readU16(program, argsStart + 20);
                if (target >= programLength)
                    revert ProgramJumpTargetOutOfRange(target, programLength);
                if (token != tokenInAddress && token != tokenOutAddress)
                    revert ProgramDecodeError(pc);
                hasControl = true;
            } else if (opcode == OP_JUMP_IF_TOKEN_OUT) {
                if (argsLength != 22) revert ProgramDecodeError(pc);
                address token = _readAddress(program, argsStart);
                uint16 target = _readU16(program, argsStart + 20);
                if (target >= programLength)
                    revert ProgramJumpTargetOutOfRange(target, programLength);
                if (token != tokenInAddress && token != tokenOutAddress)
                    revert ProgramDecodeError(pc);
                hasControl = true;
            } else if (opcode == OP_XYC_SWAP) {
                if (argsLength != 0) revert ProgramDecodeError(pc);
                mask |= (uint256(1) << _M_XYC);
            } else if (opcode == OP_FLAT_FEE) {
                if (argsLength != 2) revert ProgramDecodeError(pc);
                uint16 bps = _readU16(program, argsStart);
                if (bps < MIN_FLAT_FEE_BPS)
                    revert ProgramFeeTooLow(opcode, MIN_FLAT_FEE_BPS, bps);
                mask |= (uint256(1) << _M_FLAT);
            } else if (opcode == OP_PROGRESSIVE_FEE) {
                if (argsLength != 2) revert ProgramDecodeError(pc);
                uint16 bps = _readU16(program, argsStart);
                if (bps < MIN_PROGRESSIVE_FEE_BPS)
                    revert ProgramFeeTooLow(
                        opcode,
                        MIN_PROGRESSIVE_FEE_BPS,
                        bps
                    );
                mask |= (uint256(1) << _M_PROGRESSIVE);
            } else if (opcode == OP_PROTOCOL_FEE) {
                if (argsLength != 2) revert ProgramDecodeError(pc);
                uint16 bps = _readU16(program, argsStart);
                if (bps < MIN_PROTOCOL_FEE_BPS)
                    revert ProgramFeeTooLow(opcode, MIN_PROTOCOL_FEE_BPS, bps);
                mask |= (uint256(1) << _M_PROTOCOL);
            } else {
                revert ProgramContainsUnknownOpcode(opcode);
            }

            pc = nextPC;
        }

        if (!hasControl) revert ProgramMissingControlFlow();
        _requireBit(mask, _M_DEADLINE, OP_DEADLINE);
        _requireBit(mask, _M_SALT, OP_SALT);
        _requireBit(mask, _M_XYC, OP_XYC_SWAP);
        _requireBit(mask, _M_FLAT, OP_FLAT_FEE);
        _requireBit(mask, _M_PROGRESSIVE, OP_PROGRESSIVE_FEE);
        _requireBit(mask, _M_PROTOCOL, OP_PROTOCOL_FEE);
    }

    function _requireBit(uint256 mask, uint8 bit, uint8 opcode) internal pure {
        if ((mask & (uint256(1) << bit)) == 0)
            revert ProgramMissingOpcode(opcode);
    }

    function _readU16(
        bytes memory data,
        uint256 index
    ) internal pure returns (uint16 value) {
        if (index + 2 > data.length) revert ProgramDecodeError(index);
        assembly ("memory-safe") {
            value := shr(240, mload(add(add(data, 0x20), index)))
        }
    }

    function _readU40(
        bytes memory data,
        uint256 index
    ) internal pure returns (uint40 value) {
        if (index + 5 > data.length) revert ProgramDecodeError(index);
        assembly ("memory-safe") {
            value := shr(216, mload(add(add(data, 0x20), index)))
        }
    }

    function _readAddress(
        bytes memory data,
        uint256 index
    ) internal pure returns (address addr) {
        if (index + 20 > data.length) revert ProgramDecodeError(index);
        assembly ("memory-safe") {
            addr := shr(96, mload(add(add(data, 0x20), index)))
        }
    }

    function _makerExec(
        address target,
        bytes memory data
    ) internal returns (bytes memory ret) {
        ret = makerActor.exec(target, data);
    }

    function _makerCreateOrder(
        address tokenInAddress,
        address tokenOutAddress,
        uint256 amountInPerFill,
        uint256 maxOut,
        bytes32 strategyHash,
        bool useVirtualBalance,
        bool replayGuard,
        uint256 reserveIn,
        uint256 reserveOut,
        bytes memory program
    ) internal returns (uint256 orderId) {
        bytes memory ret = _makerExec(
            address(router),
            abi.encodeWithSelector(
                VentusRouter.createOrder.selector,
                tokenInAddress,
                tokenOutAddress,
                amountInPerFill,
                maxOut,
                strategyHash,
                useVirtualBalance,
                replayGuard,
                reserveIn,
                reserveOut,
                program
            )
        );

        orderId = abi.decode(ret, (uint256));
    }

    function ventusNoiseTick_31c9(uint256 n) external {
        address learner = tx.origin;
        uint256 next = ventusNoiseCounter_31c9[learner] + (n % 17) + 1;
        ventusNoiseCounter_31c9[learner] = next;
        ventusNoiseMark_31c9[learner] = keccak256(
            abi.encodePacked(block.timestamp, learner, next)
        );
    }

    function ventusNoiseWipe_31c9() external {
        address learner = tx.origin;
        delete ventusNoiseCounter_31c9[learner];
        delete ventusNoiseMark_31c9[learner];
    }
}
