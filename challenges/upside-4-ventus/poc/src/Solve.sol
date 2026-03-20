// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @title SolveLib
/// @notice Pure witness-derivation functions for the upside-4-ventus CTF exploit.
///         All hash formulas mirror the exact on-chain logic in VentusProgramArena.sol.
library SolveLib {
    // -------------------------------------------------------------------------
    // Draft-stage constants (mirrors VentusProgramArena)
    // -------------------------------------------------------------------------
    uint8 internal constant _DRAFT_BEGUN            = 1;
    uint8 internal constant _DRAFT_CONTROL_OPCODE   = 2;
    uint8 internal constant _DRAFT_CONTROL_TOKEN    = 3;
    uint8 internal constant _DRAFT_CONTROL_TARGET   = 4;
    uint8 internal constant _DRAFT_CONTROL          = 5;
    uint8 internal constant _DRAFT_FLAT             = 6;
    uint8 internal constant _DRAFT_PROGRESSIVE      = 7;
    uint8 internal constant _DRAFT_PROTOCOL         = 8;
    uint8 internal constant _DRAFT_SALT             = 9;
    uint8 internal constant _DRAFT_SWAP             = 10;

    // Opcode constants
    uint8 internal constant OP_SALT             = 1;
    uint8 internal constant OP_JUMP             = 3;
    uint8 internal constant OP_XYC_SWAP         = 16;
    uint8 internal constant OP_FLAT_FEE         = 32;
    uint8 internal constant OP_PROGRESSIVE_FEE  = 33;
    uint8 internal constant OP_PROTOCOL_FEE     = 34;

    // -------------------------------------------------------------------------
    // Trace helpers — reproduce _advanceDraftStage
    // -------------------------------------------------------------------------

    /// @dev Advances trace: keccak256(abi.encodePacked(trace, payload, nextStage))
    function _advance(bytes32 trace, bytes memory payload, uint8 nextStage)
        internal pure returns (bytes32)
    {
        return keccak256(abi.encodePacked(trace, payload, nextStage));
    }

    // -------------------------------------------------------------------------
    // Individual trace steps — avoids stack-too-deep in callers
    // -------------------------------------------------------------------------

    /// @notice trace0: initial trace from beginProgramDraft
    function traceAfterBegin(
        address learner,
        address challenge,
        uint40 deadline
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            learner,
            deadline,
            challenge,
            uint256(_DRAFT_BEGUN)
        ));
    }

    /// @notice trace1: after stageControlOpcode(OP_JUMP=3)
    function traceAfterControlOpcode(bytes32 trace0) internal pure returns (bytes32) {
        return _advance(trace0, abi.encodePacked(uint8(OP_JUMP)), _DRAFT_CONTROL_OPCODE);
    }

    /// @notice trace2: after stageControlToken(address(0))
    function traceAfterControlToken(bytes32 trace1) internal pure returns (bytes32) {
        return _advance(trace1, abi.encodePacked(address(0)), _DRAFT_CONTROL_TOKEN);
    }

    /// @notice trace3: after stageControlTarget(33)
    function traceAfterControlTarget(bytes32 trace2) internal pure returns (bytes32) {
        return _advance(trace2, abi.encodePacked(uint16(33)), _DRAFT_CONTROL_TARGET);
    }

    /// @notice Computes controlDigest (uses baselineOut).
    ///         Called after trace3 is known.
    function computeControlDigest(
        address learner,
        address challenge,
        uint40 deadline,
        bytes32 trace3,
        uint256 baselineOut,
        uint256 budget,
        bytes32 problemHash_
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            learner,
            challenge,
            deadline,
            trace3,
            uint8(OP_JUMP),
            address(0),
            uint16(33),
            baselineOut,
            budget,
            problemHash_
        ));
    }

    /// @notice trace4: after commitControlSegment
    function traceAfterCommitControl(bytes32 trace3, bytes32 controlDigest) internal pure returns (bytes32) {
        return _advance(trace3, abi.encodePacked(controlDigest, uint16(33)), _DRAFT_CONTROL);
    }

    // -------------------------------------------------------------------------
    // Control segment note (uses baselineIn)
    // -------------------------------------------------------------------------

    function computeControlNote(
        address learner,
        address challenge,
        uint40 deadline,
        bytes32 trace3,
        uint256 baselineIn,
        uint256 budget,
        bytes32 problemHash_
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            learner,
            challenge,
            deadline,
            trace3,
            uint8(OP_JUMP),      // controlOpcode
            address(0),           // controlToken
            uint16(33),           // jumpTarget
            baselineIn,
            budget,
            problemHash_
        ));
    }

    // -------------------------------------------------------------------------
    // programHash — keccak256 of the assembled program bytes
    // -------------------------------------------------------------------------

    /// @notice Assembles the exact program bytes that _assembleProgram produces
    ///         and returns their keccak256 hash.
    ///         Layout (35 bytes):
    ///           [0-6]   OP_DEADLINE: 0x02, 0x05, bytes5(deadline)
    ///           [7-10]  OP_JUMP:     0x03, 0x02, bytes2(uint16(33))
    ///           [11-14] OP_FLAT_FEE: 0x20, 0x02, bytes2(uint16(1000))
    ///           [15-18] OP_PROG_FEE: 0x21, 0x02, bytes2(uint16(600))
    ///           [19-22] OP_PROT_FEE: 0x22, 0x02, bytes2(uint16(1000))
    ///           [23-32] OP_SALT:     0x01, 0x08, bytes8(0)
    ///           [33-34] OP_XYC_SWAP: 0x10, 0x00
    function computeProgramHash(uint40 deadline) internal pure returns (bytes32) {
        bytes memory program = abi.encodePacked(
            bytes1(0x02), bytes1(uint8(5)), bytes5(deadline),
            bytes1(0x03), bytes1(uint8(2)), bytes2(uint16(33)),
            bytes1(0x20), bytes1(uint8(2)), bytes2(uint16(1000)),
            bytes1(0x21), bytes1(uint8(2)), bytes2(uint16(600)),
            bytes1(0x22), bytes1(uint8(2)), bytes2(uint16(1000)),
            bytes1(0x01), bytes1(uint8(8)), bytes8(0),
            bytes1(0x10), bytes1(uint8(0))
        );
        return keccak256(program);
    }

    // -------------------------------------------------------------------------
    // draftWitness
    // -------------------------------------------------------------------------

    function computeDraftWitness(
        address learner,
        address challenge,
        uint256 orderId,
        bytes32 programHash_,
        uint256 baselineIn,
        uint256 baselineOut,
        uint256 budget,
        bytes32 problemHash_
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            learner,
            challenge,
            orderId,
            programHash_,
            baselineIn,
            baselineOut,
            budget,
            problemHash_
        ));
    }

    // -------------------------------------------------------------------------
    // executionWindowArm
    // -------------------------------------------------------------------------

    function computeExecutionWindowArm(
        address learner,
        address challenge,
        uint256 orderId,
        bytes32 programHash_,
        bytes32 draftWitness_,
        uint256 baselineIn,
        uint256 baselineOut,
        uint256 budget,
        bytes32 problemHash_
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            learner,
            challenge,
            orderId,
            programHash_,
            draftWitness_,
            baselineIn,
            baselineOut,
            budget,
            problemHash_
        ));
    }

    // -------------------------------------------------------------------------
    // checkpointAnchor (initial, set by openExecutionWindow)
    // -------------------------------------------------------------------------

    function computeInitialCheckpointAnchor(
        address learner,
        uint256 orderId,
        bytes32 programHash_,
        uint256 baselineIn,
        uint256 baselineOut
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            learner,
            orderId,
            programHash_,
            baselineIn,
            baselineOut
        ));
    }

    // -------------------------------------------------------------------------
    // executionSliceNote  (passed to stageExecutionSlice)
    // -------------------------------------------------------------------------

    function computeExecutionSliceNote(
        address learner,
        address challenge,
        uint256 orderId,
        bytes32 checkpointAnchor_,
        uint256 nextSliceCount,   // sliceCount + 1
        uint256 fills,
        bytes32 programHash_,
        bytes32 draftWitness_
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            learner,
            challenge,
            orderId,
            checkpointAnchor_,
            nextSliceCount,
            fills,
            programHash_,
            draftWitness_
        ));
    }

    // -------------------------------------------------------------------------
    // executionSliceStage  (returned by stageExecutionSlice)
    // -------------------------------------------------------------------------

    function computeExecutionSliceStage(
        address learner,
        address challenge,
        uint256 orderId,
        bytes32 checkpointAnchor_,
        uint256 nextSliceCount,   // sliceCount + 1
        uint256 fills,
        uint256 baselineIn,
        uint256 budget,
        bytes32 programHash_
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            learner,
            challenge,
            orderId,
            checkpointAnchor_,
            nextSliceCount,
            fills,
            baselineIn,
            budget,
            programHash_
        ));
    }

    // -------------------------------------------------------------------------
    // checkpointWitness  (passed to checkpointExecution — NO address(challenge))
    // -------------------------------------------------------------------------

    function computeCheckpointWitness(
        address learner,
        uint256 orderId,
        bytes32 checkpointAnchor_,
        uint256 nextSliceCount,
        uint256 totalSpentIn,
        uint256 totalReceivedOut,
        bytes32 programHash_
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            learner,
            orderId,
            checkpointAnchor_,
            nextSliceCount,
            totalSpentIn,
            totalReceivedOut,
            programHash_
        ));
    }

    // -------------------------------------------------------------------------
    // Update checkpointAnchor after checkpointExecution (POST-update values)
    // -------------------------------------------------------------------------

    function updateCheckpointAnchor(
        bytes32 oldAnchor,
        bytes32 cpWitness,
        uint256 newSliceCount,   // POST-update
        uint256 newSpentIn,      // POST-update
        uint256 newReceivedOut   // POST-update
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            oldAnchor,
            cpWitness,
            newSliceCount,
            newSpentIn,
            newReceivedOut
        ));
    }

    // -------------------------------------------------------------------------
    // preFinalizeWitness == sealWitness (identical derivation)
    // -------------------------------------------------------------------------

    function computePreFinalizeWitness(
        address learner,
        address challenge,
        uint256 orderId,
        bytes32 checkpointAnchor_,
        uint256 sliceCount,
        uint256 spentIn,
        uint256 receivedOut,
        bytes32 programHash_
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(
            learner,
            challenge,
            orderId,
            checkpointAnchor_,
            sliceCount,
            spentIn,
            receivedOut,
            programHash_
        ));
    }

    // -------------------------------------------------------------------------
    // Convenience: problem hash
    // -------------------------------------------------------------------------

    function problemHash() internal pure returns (bytes32) {
        return keccak256(abi.encodePacked("Ventus_VM_Path_Challenge"));
    }
}
