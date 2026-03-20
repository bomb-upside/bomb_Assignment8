// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "forge-std/Script.sol";

interface IERC20Like {
    function approve(address spender, uint256 amount) external returns (bool);
}

interface IVentusChallenge {
    function register() external returns (bool);
    function challengeRegistered() external view returns (bool);
    function challenger() external view returns (address);

    function isSolved() external view returns (bool);
    function solve() external returns (address learner, bool solved, bytes32 hash);
    function isRegistered(address learner) external view returns (bool);

    function problemHash() external pure returns (bytes32);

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
        );

    function baselineInByLearner(address learner) external view returns (uint256);
    function baselineOutByLearner(address learner) external view returns (uint256);
    function budgetByLearner(address learner) external view returns (uint256);

    function beginProgramDraft(uint40 deadline) external;
    function stageControlOpcode(uint8 opcode) external;
    function stageControlToken(address token) external;
    function stageControlTarget(uint16 jumpTarget) external;
    function commitControlSegment(bytes32 controlNote)
        external
        returns (bytes32 controlDigest);
    function appendFlatFeeSegment(uint16 bps) external;
    function appendProgressiveFeeSegment(uint16 bps) external;
    function appendProtocolFeeSegment(uint16 bps) external;
    function appendSaltSegment(bytes8 saltValue) external;
    function appendSwapSegment() external;
    function commitProgramDraft() external returns (bytes32 programHash);
    function attestProgramDraft(bytes32 witness)
        external
        returns (bytes32 expectedWitness);
    function armExecutionWindow(bytes32 witness)
        external
        returns (bytes32 expectedWitness);
    function openExecutionWindow(uint256 orderId) external;

    function executionCheckpointContext()
        external
        view
        returns (
            bool pending,
            uint256 nextSliceCount,
            uint256 spentIn,
            uint256 receivedOut,
            bytes32 checkpointAnchor
        );

    function stageExecutionSlice(uint256 fills, bytes32 note)
        external
        returns (bytes32 stageDigest);
    function executeExecutionSlice(uint256 fills)
        external
        returns (uint256 amountIn, uint256 amountOut);
    function checkpointExecution(bytes32 witness) external;
    function preFinalizeExecutionWindow(bytes32 witness)
        external
        returns (bytes32 expectedWitness);
    function finalizeExecutionWindow() external;
    function sealExecutionWindow(bytes32 witness)
        external
        returns (bytes32 expectedWitness);
}

contract Solve is Script {
    uint8 private constant OP_JUMP = 3;
    uint8 private constant _DRAFT_BEGUN = 1;
    uint8 private constant _DRAFT_CONTROL_OPCODE = 2;
    uint8 private constant _DRAFT_CONTROL_TOKEN = 3;
    uint8 private constant _DRAFT_CONTROL_TARGET = 4;

    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address challengeAddr = vm.envAddress("CONTRACT_ADDRESS");
        address learner = vm.addr(pk);

        IVentusChallenge challenge = IVentusChallenge(challengeAddr);

        vm.startBroadcast(pk);

        if (!challenge.challengeRegistered()) {
            challenge.register();
        } else {
            require(challenge.challenger() == learner, "already registered by other");
        }

        require(challenge.isRegistered(learner), "learner not registered");

        (
            address tokenInAddr,
            ,
            ,
            ,
            ,
            uint256 orderId,

        ) = challenge.challengeInfo();

        uint256 baselineIn = challenge.baselineInByLearner(learner);
        uint256 baselineOut = challenge.baselineOutByLearner(learner);
        uint256 budget = challenge.budgetByLearner(learner);
        bytes32 pHash = challenge.problemHash();

        uint40 deadline = uint40(block.timestamp + 1 days);
        uint16 jumpTarget = _xycOpcodeOffset();

        challenge.beginProgramDraft(deadline);
        challenge.stageControlOpcode(OP_JUMP);
        challenge.stageControlToken(address(0));
        challenge.stageControlTarget(jumpTarget);

        bytes32 controlNote = _deriveControlNote(
            learner,
            challengeAddr,
            deadline,
            OP_JUMP,
            address(0),
            jumpTarget,
            baselineIn,
            budget,
            pHash
        );

        challenge.commitControlSegment(controlNote);
        challenge.appendFlatFeeSegment(1000);
        challenge.appendProgressiveFeeSegment(600);
        challenge.appendProtocolFeeSegment(1000);
        challenge.appendSaltSegment(bytes8(uint64(0xfeedfacecafebeef)));
        challenge.appendSwapSegment();

        bytes32 programHash = challenge.commitProgramDraft();

        bytes32 draftWitness = keccak256(
            abi.encodePacked(
                learner,
                challengeAddr,
                orderId,
                programHash,
                baselineIn,
                baselineOut,
                budget,
                pHash
            )
        );
        challenge.attestProgramDraft(draftWitness);

        bytes32 armWitness = keccak256(
            abi.encodePacked(
                learner,
                challengeAddr,
                orderId,
                programHash,
                draftWitness,
                baselineIn,
                baselineOut,
                budget,
                pHash
            )
        );
        challenge.armExecutionWindow(armWitness);
        challenge.openExecutionWindow(orderId);

        IERC20Like(tokenInAddr).approve(challengeAddr, type(uint256).max);

        _runSlice(challenge, learner, challengeAddr, 4, orderId, programHash, draftWitness, baselineIn, budget);
        _runSlice(challenge, learner, challengeAddr, 4, orderId, programHash, draftWitness, baselineIn, budget);
        _runSlice(challenge, learner, challengeAddr, 4, orderId, programHash, draftWitness, baselineIn, budget);

        (
            bool pending,
            uint256 nextSliceCount,
            uint256 spentIn,
            uint256 receivedOut,
            bytes32 checkpointAnchor
        ) = challenge.executionCheckpointContext();
        require(!pending, "pending checkpoint");

        uint256 sliceCount = nextSliceCount - 1;

        bytes32 preFinalizeWitness = keccak256(
            abi.encodePacked(
                learner,
                challengeAddr,
                orderId,
                checkpointAnchor,
                sliceCount,
                spentIn,
                receivedOut,
                programHash
            )
        );
        challenge.preFinalizeExecutionWindow(preFinalizeWitness);
        challenge.finalizeExecutionWindow();

        bytes32 sealWitness = keccak256(
            abi.encodePacked(
                learner,
                challengeAddr,
                orderId,
                checkpointAnchor,
                sliceCount,
                spentIn,
                receivedOut,
                programHash
            )
        );
        challenge.sealExecutionWindow(sealWitness);

        (, bool solved, ) = challenge.solve();
        require(solved && challenge.isSolved(), "not solved");

        vm.stopBroadcast();
    }

    function _runSlice(
        IVentusChallenge challenge,
        address learner,
        address challengeAddr,
        uint256 fills,
        uint256 orderId,
        bytes32 programHash,
        bytes32 draftWitness,
        uint256 baselineIn,
        uint256 budget
    ) internal {
        (
            bool pending,
            uint256 nextSliceCount,
            uint256 spentIn,
            uint256 receivedOut,
            bytes32 checkpointAnchor
        ) = challenge.executionCheckpointContext();
        require(!pending, "checkpoint pending");

        bytes32 note = keccak256(
            abi.encodePacked(
                learner,
                challengeAddr,
                orderId,
                checkpointAnchor,
                nextSliceCount,
                fills,
                programHash,
                draftWitness
            )
        );

        challenge.stageExecutionSlice(fills, note);
        (uint256 amountIn, uint256 amountOut) = challenge.executeExecutionSlice(fills);

        bytes32 checkpointWitness = keccak256(
            abi.encodePacked(
                learner,
                orderId,
                checkpointAnchor,
                nextSliceCount,
                spentIn + amountIn,
                receivedOut + amountOut,
                programHash
            )
        );
        challenge.checkpointExecution(checkpointWitness);

        // quiet compiler warning on unused vars in case of future refactor
        baselineIn;
        budget;
    }

    function _xycOpcodeOffset() internal pure returns (uint16) {
        return uint16(7 + 4 + 4 + 4 + 4 + 10);
    }

    function _deriveControlNote(
        address learner_,
        address challengeAddr,
        uint40 deadline,
        uint8 opcode,
        address token,
        uint16 jumpTarget,
        uint256 baselineIn,
        uint256 budget,
        bytes32 pHash
    ) internal pure returns (bytes32) {
        bytes32 trace0 = keccak256(
            abi.encodePacked(learner_, deadline, challengeAddr, uint256(_DRAFT_BEGUN))
        );
        bytes32 trace1 = keccak256(
            abi.encodePacked(trace0, abi.encodePacked(opcode), uint8(_DRAFT_CONTROL_OPCODE))
        );
        bytes32 trace2 = keccak256(
            abi.encodePacked(trace1, abi.encodePacked(token), uint8(_DRAFT_CONTROL_TOKEN))
        );
        bytes32 trace3 = keccak256(
            abi.encodePacked(trace2, abi.encodePacked(jumpTarget), uint8(_DRAFT_CONTROL_TARGET))
        );

        return keccak256(
            abi.encodePacked(
                learner_,
                challengeAddr,
                deadline,
                trace3,
                opcode,
                token,
                jumpTarget,
                baselineIn,
                budget,
                pHash
            )
        );
    }
}
