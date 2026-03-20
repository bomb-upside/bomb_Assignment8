// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IVentusToken} from "./VentusToken.sol";
import {VentusVault} from "./VentusVault.sol";

contract VentusRouter {
    error InvalidOrderConfig();
    error InvalidOrderId(uint256 orderId);
    error InactiveOrder(uint256 orderId);
    error ReplayLimitExceeded(uint256 maxOut, uint256 attemptedOut);
    error VirtualBalanceNotEnough(uint256 available, uint256 needed);
    error VirtualSlotInactive();
    error ProgramTooShort(uint256 length);
    error ProgramTooLong(uint256 length);
    error ProgramDecodeError(uint256 pc);
    error UnknownOpcode(uint8 opcode);
    error JumpTargetOutOfRange(uint16 target, uint256 programLength);
    error StepLimitExceeded(uint256 steps);
    error SwapInstructionMissing();
    error DeadlineReached(uint40 deadline);
    error InvalidFeeBps(uint16 bps);

    struct Order {
        address maker;
        address tokenIn;
        address tokenOut;
        uint256 amountInPerFill;
        uint256 maxOut;
        bytes32 strategyHash;
        bool useVirtualBalance;
        bool replayGuard;
        bool active;
        uint256 reserveIn;
        uint256 reserveOut;
        bytes program;
    }

    uint256 public constant BPS = 10_000;
    uint256 public constant MAX_PROGRAM_BYTES = 512;
    uint256 public constant MAX_VM_STEPS = 64;
    uint256 public constant PROGRESSIVE_STEP_OUT = 40 ether;
    uint256 public constant PROGRESSIVE_STEP_BPS = 75;
    uint16 public constant PROGRESSIVE_MAX_BPS = 3_500;

    uint8 public constant OP_SALT = 1;
    uint8 public constant OP_DEADLINE = 2;
    uint8 public constant OP_JUMP = 3;
    uint8 public constant OP_JUMP_IF_TOKEN_IN = 4;
    uint8 public constant OP_JUMP_IF_TOKEN_OUT = 5;
    uint8 public constant OP_XYC_SWAP = 16;
    uint8 public constant OP_FLAT_FEE = 32;
    uint8 public constant OP_PROGRESSIVE_FEE = 33;
    uint8 public constant OP_PROTOCOL_FEE = 34;

    VentusVault public immutable vault;
    uint256 public nextOrderId;

    struct VMState {
        uint256 pc;
        uint256 steps;
        uint256 amountOut;
        uint256 protocolFeeOut;
        bool hasSwap;
    }

    mapping(uint256 => Order) public orders;
    mapping(uint256 => uint256) public filledOutByOrder;
    mapping(uint256 => mapping(address => uint256))
        public filledOutByOrderByTaker;
    mapping(uint256 => uint256) public protocolFeeCollectedByOrder;
    mapping(uint256 => bytes32) public programHashByOrder;

    event OrderCreated(
        uint256 indexed orderId,
        address indexed maker,
        address indexed tokenIn,
        address tokenOut,
        uint256 amountInPerFill,
        uint256 maxOut,
        bytes32 strategyHash,
        bool useVirtualBalance,
        bool replayGuard,
        uint256 reserveIn,
        uint256 reserveOut,
        bytes32 programHash
    );

    event ProgramUpdated(
        uint256 indexed orderId,
        bytes32 indexed oldProgramHash,
        bytes32 indexed newProgramHash
    );
    event Swapped(
        uint256 indexed orderId,
        address indexed taker,
        uint256 fills,
        uint256 amountIn,
        uint256 amountOut,
        uint256 protocolFeeOut
    );

    constructor(address vault_) {
        vault = VentusVault(vault_);
    }

    function createOrder(
        address tokenIn,
        address tokenOut,
        uint256 amountInPerFill,
        uint256 maxOut,
        bytes32 strategyHash,
        bool useVirtualBalance,
        bool replayGuard,
        uint256 reserveIn,
        uint256 reserveOut,
        bytes calldata program
    ) external returns (uint256 orderId) {
        if (
            tokenIn == tokenOut ||
            tokenIn == address(0) ||
            tokenOut == address(0)
        ) revert InvalidOrderConfig();
        if (amountInPerFill == 0 || reserveIn == 0 || reserveOut == 0)
            revert InvalidOrderConfig();
        if (replayGuard && maxOut == 0) revert InvalidOrderConfig();
        _validateProgramLength(program.length);

        orderId = nextOrderId;
        nextOrderId += 1;

        orders[orderId] = Order({
            maker: msg.sender,
            tokenIn: tokenIn,
            tokenOut: tokenOut,
            amountInPerFill: amountInPerFill,
            maxOut: maxOut,
            strategyHash: strategyHash,
            useVirtualBalance: useVirtualBalance,
            replayGuard: replayGuard,
            active: true,
            reserveIn: reserveIn,
            reserveOut: reserveOut,
            program: program
        });
        programHashByOrder[orderId] = keccak256(program);

        emit OrderCreated(
            orderId,
            msg.sender,
            tokenIn,
            tokenOut,
            amountInPerFill,
            maxOut,
            strategyHash,
            useVirtualBalance,
            replayGuard,
            reserveIn,
            reserveOut,
            programHashByOrder[orderId]
        );
    }

    function setOrderProgram(uint256 orderId, bytes calldata program) external {
        Order storage order = orders[orderId];
        if (order.maker == address(0)) revert InvalidOrderId(orderId);
        if (msg.sender != order.maker) revert InvalidOrderConfig();
        _validateProgramLength(program.length);

        bytes32 oldHash = programHashByOrder[orderId];
        order.program = program;
        bytes32 newHash = keccak256(program);
        programHashByOrder[orderId] = newHash;

        emit ProgramUpdated(orderId, oldHash, newHash);
    }

    function setOrderActive(uint256 orderId, bool active) external {
        Order storage order = orders[orderId];
        if (order.maker == address(0)) revert InvalidOrderId(orderId);
        if (msg.sender != order.maker) revert InvalidOrderConfig();
        order.active = active;
    }

    function getOrderProgram(
        uint256 orderId
    ) external view returns (bytes memory) {
        Order storage order = orders[orderId];
        if (order.maker == address(0)) revert InvalidOrderId(orderId);
        return order.program;
    }

    function swap(
        uint256 orderId,
        uint256 fills
    ) external returns (uint256 amountIn, uint256 amountOut) {
        if (fills == 0) revert InvalidOrderConfig();

        Order storage order = orders[orderId];
        if (order.maker == address(0)) revert InvalidOrderId(orderId);
        if (!order.active) revert InactiveOrder(orderId);

        amountIn = fills * order.amountInPerFill;
        uint256 protocolFeeOut;
        (amountOut, protocolFeeOut) = _runProgram(orderId, order, amountIn);

        if (order.replayGuard) {
            uint256 nextFilled = filledOutByOrder[orderId] + amountOut;
            if (nextFilled > order.maxOut)
                revert ReplayLimitExceeded(order.maxOut, nextFilled);
            filledOutByOrder[orderId] = nextFilled;
        }

        filledOutByOrderByTaker[orderId][msg.sender] += amountOut;
        protocolFeeCollectedByOrder[orderId] += protocolFeeOut;

        _transferOut(order, amountOut);
        _transferIn(order, amountIn);

        emit Swapped(
            orderId,
            msg.sender,
            fills,
            amountIn,
            amountOut,
            protocolFeeOut
        );
    }

    function _transferOut(Order storage order, uint256 amountOut) internal {
        if (order.useVirtualBalance) {
            (uint256 available, bool active) = vault.safeBalance(
                order.maker,
                address(this),
                order.strategyHash,
                order.tokenOut
            );
            if (!active) revert VirtualSlotInactive();
            if (available < amountOut)
                revert VirtualBalanceNotEnough(available, amountOut);
            vault.pull(
                order.maker,
                order.strategyHash,
                order.tokenOut,
                amountOut,
                msg.sender
            );
        } else {
            require(
                IVentusToken(order.tokenOut).transferFrom(
                    order.maker,
                    msg.sender,
                    amountOut
                ),
                "ERR"
            );
        }
    }

    function _transferIn(Order storage order, uint256 amountIn) internal {
        require(
            IVentusToken(order.tokenIn).transferFrom(
                msg.sender,
                order.maker,
                amountIn
            ),
            "ERR"
        );
    }

    function _runProgram(
        uint256 orderId,
        Order storage order,
        uint256 amountIn
    ) internal view returns (uint256 amountOut, uint256 protocolFeeOut) {
        bytes memory program = order.program;
        VMState memory st;

        while (st.pc < program.length) {
            _runStep(orderId, order, amountIn, program, st);
        }

        if (!st.hasSwap) revert SwapInstructionMissing();
        amountOut = st.amountOut;
        protocolFeeOut = st.protocolFeeOut;
    }

    function _runStep(
        uint256 orderId,
        Order storage order,
        uint256 amountIn,
        bytes memory program,
        VMState memory st
    ) internal view {
        if (st.steps >= MAX_VM_STEPS) revert StepLimitExceeded(st.steps);
        unchecked {
            st.steps += 1;
        }

        uint256 pc = st.pc;
        if (pc + 2 > program.length) revert ProgramDecodeError(pc);

        uint8 opcode = uint8(program[pc]);
        uint8 argsLength = uint8(program[pc + 1]);
        uint256 argsStart = pc + 2;
        uint256 nextPc = argsStart + argsLength;
        if (nextPc > program.length) revert ProgramDecodeError(pc);
        st.pc = nextPc;

        if (opcode == OP_SALT) {
            return;
        }
        if (opcode == OP_DEADLINE) {
            _handleDeadline(program, argsStart, argsLength);
            return;
        }
        if (opcode == OP_JUMP) {
            st.pc = _decodeJump(program, argsStart, argsLength);
            if (st.pc >= program.length)
                revert JumpTargetOutOfRange(uint16(st.pc), program.length);
            return;
        }
        if (opcode == OP_JUMP_IF_TOKEN_IN) {
            uint16 target = _decodeJumpIf(
                program,
                argsStart,
                argsLength,
                order.tokenIn
            );
            if (target != type(uint16).max) {
                if (target >= program.length)
                    revert JumpTargetOutOfRange(target, program.length);
                st.pc = target;
            }
            return;
        }
        if (opcode == OP_JUMP_IF_TOKEN_OUT) {
            uint16 target = _decodeJumpIf(
                program,
                argsStart,
                argsLength,
                order.tokenOut
            );
            if (target != type(uint16).max) {
                if (target >= program.length)
                    revert JumpTargetOutOfRange(target, program.length);
                st.pc = target;
            }
            return;
        }
        if (opcode == OP_XYC_SWAP) {
            if (argsLength != 0) revert ProgramDecodeError(argsStart - 2);
            st.amountOut = _xycAmountOut(
                amountIn,
                order.reserveIn,
                order.reserveOut
            );
            st.hasSwap = true;
            return;
        }
        if (opcode == OP_FLAT_FEE) {
            st.amountOut = _applyFlatFee(
                program,
                argsStart,
                argsLength,
                st.amountOut
            );
            return;
        }
        if (opcode == OP_PROGRESSIVE_FEE) {
            st.amountOut = _applyProgressiveFee(
                orderId,
                program,
                argsStart,
                argsLength,
                st.amountOut
            );
            return;
        }
        if (opcode == OP_PROTOCOL_FEE) {
            uint256 protocolFee;
            (st.amountOut, protocolFee) = _applyProtocolFeeFromInstruction(
                program,
                argsStart,
                argsLength,
                st.amountOut
            );
            st.protocolFeeOut += protocolFee;
            return;
        }

        revert UnknownOpcode(opcode);
    }

    function _handleDeadline(
        bytes memory program,
        uint256 argsStart,
        uint8 argsLength
    ) internal view {
        if (argsLength != 5) revert ProgramDecodeError(argsStart - 2);
        uint40 deadline = _readU40(program, argsStart);
        if (block.timestamp > deadline) revert DeadlineReached(deadline);
    }

    function _decodeJump(
        bytes memory program,
        uint256 argsStart,
        uint8 argsLength
    ) internal pure returns (uint16 target) {
        if (argsLength != 2) revert ProgramDecodeError(argsStart - 2);
        target = _readU16(program, argsStart);
    }

    function _decodeJumpIf(
        bytes memory program,
        uint256 argsStart,
        uint8 argsLength,
        address expectedToken
    ) internal pure returns (uint16 target) {
        if (argsLength != 22) revert ProgramDecodeError(argsStart - 2);
        address token = _readAddress(program, argsStart);
        target = _readU16(program, argsStart + 20);
        if (token != expectedToken) {
            return type(uint16).max;
        }
    }

    function _applyFlatFee(
        bytes memory program,
        uint256 argsStart,
        uint8 argsLength,
        uint256 amountOut
    ) internal pure returns (uint256) {
        uint16 bps = _readFeeBps(program, argsStart, argsLength);
        return _applyFee(amountOut, bps);
    }

    function _applyProgressiveFee(
        uint256 orderId,
        bytes memory program,
        uint256 argsStart,
        uint8 argsLength,
        uint256 amountOut
    ) internal view returns (uint256) {
        uint16 baseBps = _readFeeBps(program, argsStart, argsLength);
        uint256 tier = filledOutByOrder[orderId] / PROGRESSIVE_STEP_OUT;
        uint256 dynamicBps = uint256(baseBps) + (tier * PROGRESSIVE_STEP_BPS);
        if (dynamicBps > PROGRESSIVE_MAX_BPS) {
            dynamicBps = PROGRESSIVE_MAX_BPS;
        }
        uint16 dynamicBps16 = uint16(dynamicBps);
        return _applyFee(amountOut, dynamicBps16);
    }

    function _applyProtocolFeeFromInstruction(
        bytes memory program,
        uint256 argsStart,
        uint8 argsLength,
        uint256 amountOut
    ) internal pure returns (uint256 netAmountOut, uint256 protocolFeeOut) {
        uint16 bps = _readFeeBps(program, argsStart, argsLength);
        return _applyProtocolFee(amountOut, bps);
    }

    function _readFeeBps(
        bytes memory program,
        uint256 argsStart,
        uint8 argsLength
    ) internal pure returns (uint16 bps) {
        if (argsLength != 2) revert ProgramDecodeError(argsStart - 2);
        bps = _readU16(program, argsStart);
        _requireBps(bps);
    }

    function _xycAmountOut(
        uint256 amountIn,
        uint256 reserveIn,
        uint256 reserveOut
    ) internal pure returns (uint256) {
        return (amountIn * reserveOut) / (reserveIn + amountIn);
    }

    function _applyFee(
        uint256 amount,
        uint16 bps
    ) internal pure returns (uint256) {
        if (amount == 0) return 0;
        return (amount * (BPS - bps)) / BPS;
    }

    function _applyProtocolFee(
        uint256 amount,
        uint16 bps
    ) internal pure returns (uint256 netAmount, uint256 protocolFee) {
        if (amount == 0) return (0, 0);
        protocolFee = (amount * bps) / BPS;
        netAmount = amount - protocolFee;
    }

    function _validateProgramLength(uint256 length) internal pure {
        if (length < 2) revert ProgramTooShort(length);
        if (length > MAX_PROGRAM_BYTES) revert ProgramTooLong(length);
    }

    function _requireBps(uint16 bps) internal pure {
        if (bps >= BPS) revert InvalidFeeBps(bps);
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
}
