# Threat Model & Scenarios: upside-4-ventus

## 6-Axis Classification

### Actor

- Actor: `Learner / Challenger EOA`
  - Privilege: Can call all externally exposed learner flow functions once registered+initialized.
  - Evidence: `Challenge.sol:19-27`, `VentusProgramArena.sol:288-792`.

- Actor: `Unregistered external caller`
  - Privilege: Can call public external methods, but most arena state-changing functions gate through `_activeLearner()`.
  - Evidence: `VentusProgramArena.sol:896-900`.

- Actor: `Maker controller (VentusProgramArena)`
  - Privilege: Exclusive caller of `VentusMaker.exec`, indirectly controls router/vault configuration for maker-owned order.
  - Evidence: `VentusMaker.sol:14-23`, `VentusProgramArena.sol:1325-1330`.

- Actor: `Router taker (any caller of router.swap)`
  - Privilege: Can execute fill path on active orders.
  - Evidence: `VentusRouter.sol:193-228`.

- Actor: `Token owner (arena contract)`
  - Privilege: Can mint `vIN`/`vOUT`.
  - Evidence: `VentusToken.sol:21`, `69-76`, `VentusProgramArena.sol:200-213`, `794-799`.

### Entity

- Entity: `Challenge`
  - Role: One-time registration and top-level solved query.
  - Boundary: `register()` callable by first caller only; binds `challenger` using `tx.origin`.
  - Evidence: `Challenge.sol:12-13`, `19-33`.

- Entity: `BaseChallenge`
  - Role: Registration/init/solve lifecycle state machine.
  - Boundary: Uses `tx.origin` for learner identity and mapping keys.
  - Evidence: `BaseChallenge.sol:10-13`, `21-51`.

- Entity: `VentusProgramArena`
  - Role: Program draft composition, witness-based execution window, solve verification.
  - Boundary: State-changing learner flow requires registration+initialization via `_activeLearner()`.
  - Evidence: `VentusProgramArena.sol:288-792`, `896-907`, `802-890`.

- Entity: `VentusRouter`
  - Role: VM interpreter for per-order bytecode program and swap settlement.
  - Boundary: Maker-only order mutation (`setOrderProgram`, `setOrderActive`), but `swap` is open.
  - Evidence: `VentusRouter.sol:164-183`, `193-228`, `271-393`.

- Entity: `VentusVault`
  - Role: Virtual slot ledger for maker/app/strategy/token and token pull/push.
  - Boundary: `pull` binds slot app to `msg.sender`; `ship/dock` scoped by caller as maker.
  - Evidence: `VentusVault.sol:53-69`, `81-120`.

- Entity: `VentusMaker`
  - Role: Call proxy that executes arbitrary calls only for controller.
  - Boundary: `onlyController` gate.
  - Evidence: `VentusMaker.sol:14-23`.

- Entity: `VentusToken`
  - Role: ERC20-like transfer/allowance/mint asset contracts.
  - Boundary: `mint` is owner-only.
  - Evidence: `VentusToken.sol:44-76`.

### Asset

- Asset: `Challenge solve bit for challenger`
  - Impact: Final flag gating (`Challenge.isSolved()`).
  - Evidence: `Challenge.sol:30-33`, `BaseChallenge.sol:45-50`.

- Asset: `Learner input budget (12 ether of vIN)`
  - Impact: Must be spent in constrained range to satisfy solve.
  - Evidence: `VentusProgramArena.sol:52`, `794-799`, `840-846`.

- Asset: `Maker output inventory and router virtual slot`
  - Impact: Source of learner’s `vOUT` gain and solve thresholds.
  - Evidence: `VentusProgramArena.sol:54`, `212-253`, `848-852`; `VentusVault.sol:53-63`, `81-101`.

- Asset: `Programmable order bytecode and order hash`
  - Impact: Determines VM swap result and verification consistency.
  - Evidence: `VentusRouter.sol:132-147`, `164-176`, `271-286`; `VentusProgramArena.sol:464-490`, `824-833`.

- Asset: `Witness commitments (draft/arm/slice/checkpoint/pre-finalize/seal)`
  - Impact: Required for execution lifecycle completion and verification H/I.
  - Evidence: `VentusProgramArena.sol:494-792`, `872-890`, `999-1173`.

### Flow

- Flow: `register -> registerLearner -> initializeLearner -> _init`
  - Control move: first EOA registers, then gets funded with `vIN` budget.
  - Evidence: `Challenge.sol:19-25`; `BaseChallenge.sol:21-35`; `VentusProgramArena.sol:794-799`.

- Flow: `beginProgramDraft -> stage/append* -> commitProgramDraft`
  - Control move: learner assembles constrained VM program and writes it to router order via maker proxy.
  - Evidence: `VentusProgramArena.sol:288-492`, `945-990`, `1198-1288`.

- Flow: `attestProgramDraft -> armExecutionWindow -> openExecutionWindow`
  - Control move: learner provides deterministic witnesses to enter executable state.
  - Evidence: `VentusProgramArena.sol:494-591`, `1017-1094`.

- Flow: `stageExecutionSlice -> executeExecutionSlice -> checkpointExecution`
  - Data move: staged note/ digest then swap fill and checkpoint accounting.
  - Evidence: `VentusProgramArena.sol:593-722`, `1096-1135`; `VentusRouter.sol:193-228`.

- Flow: `preFinalizeExecutionWindow -> finalizeExecutionWindow -> sealExecutionWindow`
  - Data move: finalize transfer of accumulated `vOUT` to learner and seal witness.
  - Evidence: `VentusProgramArena.sol:724-792`, `1137-1173`.

- Flow: `router.swap -> _runProgram -> _transferOut -> _transferIn`
  - Data move: amountOut calculated by VM and transferred before taking `amountIn` from taker.
  - Evidence: `VentusRouter.sol:205-219`, `271-393`, `230-269`.

### Status

- Status: `challengeRegistered` only false once.
  - Effect: only first caller sets global `challenger` identity.
  - Evidence: `Challenge.sol:8`, `12-13`, `19-22`.

- Status: Learner registration/init gates.
  - Effect: many arena functions unavailable until both true.
  - Evidence: `BaseChallenge.sol:28-34`, `42-43`; `VentusProgramArena.sol:896-900`.

- Status: Draft stage machine `_DRAFT_BEGUN ... _DRAFT_COMMITTED`.
  - Effect: strict ordering of draft operations.
  - Evidence: `VentusProgramArena.sol:80-92`, `288-492`, `902-919`.

- Status: Execution window state (`open`, `pendingCheckpoint`, `finalized`, counters).
  - Effect: sequential execution and checkpoint/finalization restrictions.
  - Evidence: `VentusProgramArena.sol:109-120`, `568-580`, `598-752`, `766-783`.

- Status: Solve verification requires aggregate state across router, tokens, and witness mappings.
  - Effect: partial progress cannot solve.
  - Evidence: `VentusProgramArena.sol:802-890`.

### Control

- Control: `onlyController` on maker proxy.
  - Effect: external users cannot directly call router/vault through maker address.
  - Evidence: `VentusMaker.sol:14-23`.

- Control: `_activeLearner()` gate on most learner write functions.
  - Effect: caller must be registered+initialized learner (by `tx.origin`).
  - Evidence: `VentusProgramArena.sol:288`, `318`, `333`, `349`, `364`, `390`, `406`, `422`, `438`, `453`, `464`, `494`, `515`, `537`, `593`, `631`, `694`, `724`, `744`, `777`, `896-900`.

- Control: Program validation requires control-flow opcode and fee/deadline/opcode set.
  - Effect: rejects malformed / underconstrained programs.
  - Evidence: `VentusProgramArena.sol:1198-1288`.

- Control: Witness equality checks on each critical transition.
  - Effect: staged/finalized execution must match expected hash derivation.
  - Evidence: `VentusProgramArena.sol:506-508`, `529-532`, `647-648`, `701-703`, `736-739`, `755-763`, `786-788`.

- Control: Router order mutation requires `msg.sender == order.maker`.
  - Effect: only maker can update order program/activity.
  - Evidence: `VentusRouter.sol:165-183`.

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | `Challenge` | Public first-caller | Sets global `challenger` via `tx.origin` and initializes learner (`Challenge.sol:19-27`). |
| `isSolved()` | `Challenge` | Public view | Reads `solvedByLearner[challenger]` (`Challenge.sol:30-33`). |
| `registerLearner()` | `BaseChallenge` | External open | Registers `tx.origin` as learner (`BaseChallenge.sol:21-24`). |
| `initializeLearner()` | `BaseChallenge` | External open (registered only) | Initializes seed and calls `_init` once (`BaseChallenge.sol:26-37`). |
| `solve()` | `BaseChallenge` | External open (registered+initialized) | Triggers `_verify` and sets solved bit (`BaseChallenge.sol:40-50`). |
| `challengeInfo()` | `VentusProgramArena` | External view | Exposes core contract addresses and order metadata (`VentusProgramArena.sol:264-286`). |
| `beginProgramDraft(uint40)` | `VentusProgramArena` | Learner only | Starts draft stage with deadline (> now + 5 min) (`VentusProgramArena.sol:288-316`). |
| `stageControlOpcode(uint8)` | `VentusProgramArena` | Learner only | Sets control opcode (`VentusProgramArena.sol:318-331`). |
| `stageControlToken(address)` | `VentusProgramArena` | Learner only | Sets token for conditional control opcodes (`VentusProgramArena.sol:333-347`). |
| `stageControlTarget(uint16)` | `VentusProgramArena` | Learner only | Sets jump target (`VentusProgramArena.sol:349-362`). |
| `commitControlSegment(bytes32)` | `VentusProgramArena` | Learner only | Commits control note and advances draft (`VentusProgramArena.sol:364-384`). |
| `appendControlSegment(...)` | `VentusProgramArena` | External | Explicitly disabled legacy path (`VentusProgramArena.sol:386-388`). |
| `appendFlatFeeSegment(uint16)` | `VentusProgramArena` | Learner only | Enforces min flat fee (`VentusProgramArena.sol:390-404`). |
| `appendProgressiveFeeSegment(uint16)` | `VentusProgramArena` | Learner only | Enforces min progressive fee (`VentusProgramArena.sol:406-420`). |
| `appendProtocolFeeSegment(uint16)` | `VentusProgramArena` | Learner only | Enforces min protocol fee (`VentusProgramArena.sol:422-436`). |
| `appendSaltSegment(bytes8)` | `VentusProgramArena` | Learner only | Adds salt opcode args (`VentusProgramArena.sol:438-451`). |
| `appendSwapSegment()` | `VentusProgramArena` | Learner only | Final opcode append (`VentusProgramArena.sol:453-462`). |
| `commitProgramDraft()` | `VentusProgramArena` | Learner only | Assembles+validates program, sets router order program via maker (`VentusProgramArena.sol:464-492`). |
| `attestProgramDraft(bytes32)` | `VentusProgramArena` | Learner only | Validates draft witness (`VentusProgramArena.sol:494-513`). |
| `armExecutionWindow(bytes32)` | `VentusProgramArena` | Learner only | Validates and stores arm witness (`VentusProgramArena.sol:515-535`). |
| `openExecutionWindow(uint256)` | `VentusProgramArena` | Learner only | Opens execution state for programmable order (`VentusProgramArena.sol:537-591`). |
| `stageExecutionSlice(uint256,bytes32)` | `VentusProgramArena` | Learner only | Stores staged slice digest (`VentusProgramArena.sol:631-652`). |
| `executeExecutionSlice(uint256)` | `VentusProgramArena` | Learner only | Executes `router.swap`, sets pending checkpoint (`VentusProgramArena.sol:593-629`). |
| `executionCheckpointHint()` | `VentusProgramArena` | External view | Returns pending/checkpoint counters for `tx.origin` (`VentusProgramArena.sol:654-672`). |
| `executionCheckpointContext()` | `VentusProgramArena` | External view | Returns checkpoint anchor/context for `tx.origin` (`VentusProgramArena.sol:674-692`). |
| `checkpointExecution(bytes32)` | `VentusProgramArena` | Learner only | Commits pending slice totals (`VentusProgramArena.sol:694-722`). |
| `preFinalizeExecutionWindow(bytes32)` | `VentusProgramArena` | Learner only | Requires >=3 checkpoints and pre-final witness (`VentusProgramArena.sol:724-742`). |
| `finalizeExecutionWindow()` | `VentusProgramArena` | Learner only | Finalizes, transfers `tokenOut` to learner (`VentusProgramArena.sol:744-775`). |
| `sealExecutionWindow(bytes32)` | `VentusProgramArena` | Learner only | Final seal witness store (`VentusProgramArena.sol:777-792`). |
| `ventusNoiseTick_31c9(uint256)` | `VentusProgramArena` | External open | Updates decoy noise mappings (`VentusProgramArena.sol:1364-1371`). |
| `ventusNoiseWipe_31c9()` | `VentusProgramArena` | External open | Clears decoy noise mappings (`VentusProgramArena.sol:1373-1377`). |
| `createOrder(...)` | `VentusRouter` | External open | Creates order with caller as maker (`VentusRouter.sol:107-162`). |
| `setOrderProgram(uint256,bytes)` | `VentusRouter` | Maker only | Updates program hash (`VentusRouter.sol:164-176`). |
| `setOrderActive(uint256,bool)` | `VentusRouter` | Maker only | Toggles order active flag (`VentusRouter.sol:178-183`). |
| `getOrderProgram(uint256)` | `VentusRouter` | External view | Reads program bytes (`VentusRouter.sol:185-191`). |
| `swap(uint256,uint256)` | `VentusRouter` | External open | Executes VM and token transfers (`VentusRouter.sol:193-228`). |
| `ship(address,bytes32,address,uint256)` | `VentusVault` | External open (caller-scoped maker) | Creates/updates virtual slot amount (`VentusVault.sol:53-63`). |
| `dock(address,bytes32,address)` | `VentusVault` | External open (caller-scoped maker) | Deactivates slot (`VentusVault.sol:65-69`). |
| `safeBalance(address,address,bytes32,address)` | `VentusVault` | External view | Reads slot amount+active (`VentusVault.sol:71-79`). |
| `pull(address,bytes32,address,uint256,address)` | `VentusVault` | External open (slot app = `msg.sender`) | Pulls from maker to recipient if slot active+enough (`VentusVault.sol:81-102`). |
| `push(address,address,bytes32,address,uint256)` | `VentusVault` | External open | Pushes from caller to maker and increases slot amount (`VentusVault.sol:104-120`). |
| `transfer/approve/transferFrom/balanceOf/allowance/mint` | `VentusToken` | Standard ERC20-like / `mint` owner-only | Token operations used by router/vault/arena (`VentusToken.sol:36-76`). |
| `exec(address,bytes)` | `VentusMaker` | Controller only | Arbitrary call primitive from arena to other contracts (`VentusMaker.sol:19-23`). |

## Scenario Candidates

### S-01 (Pattern 01: Actor -> Entity -> Asset)

Due to one-time global challenger binding without caller allowlist, an unauthorized actor can act on challenge ownership via `Challenge.register()` and impact the `solvedByLearner[challenger]` asset.

- EntryPoint: `Challenge.register()` (`Challenge.sol:19-27`)
- Evidence: first caller sets `challenger = tx.origin`, then registration is permanently closed (`Challenge.sol:12-13`, `19-22`)
- Status: Unverified (may be intended single-player behavior)

### S-02 (Pattern 02: Actor Privilege Separation Violation)

Due to `tx.origin`-based identity instead of `msg.sender`, an unauthorized intermediary contract can act on learner lifecycle functions via `registerLearner()/initializeLearner()/solve()` and impact learner state ownership assumptions.

- EntryPoint: `BaseChallenge.registerLearner()`, `initializeLearner()`, `solve()` (`BaseChallenge.sol:21-51`)
- Evidence: learner key is always `tx.origin` (`BaseChallenge.sol:22`, `27`, `41`)
- Status: Unverified

### S-03 (Pattern 03: Forced Control Between Entities)

Due to delegated maker control from learner draft commit path, an unauthorized learner can act on router order configuration via `commitProgramDraft()` and impact maker-backed output inventory in `VentusVault`.

- EntryPoint: `VentusProgramArena.commitProgramDraft()` (`VentusProgramArena.sol:464-492`)
- Evidence: commit path calls `_makerExec(router.setOrderProgram(...))` (`VentusProgramArena.sol:471-478`, `1325-1330`)
- Status: Unverified (may be intentional puzzle mechanic)

### S-04 (Pattern 04: Control / Status Conflict)

Due to deterministic witness formulas derived from public state, an unauthorized actor can act on execution-stage controls via `attestProgramDraft()/armExecutionWindow()/checkpointExecution()/preFinalizeExecutionWindow()/sealExecutionWindow()` and impact integrity assumptions of staged authorization.

- EntryPoint: `attestProgramDraft`, `armExecutionWindow`, `checkpointExecution`, `preFinalizeExecutionWindow`, `sealExecutionWindow` (`VentusProgramArena.sol:494-792`)
- Evidence: witness derivation uses contract state fields without hidden secret (`VentusProgramArena.sol:999-1173`)
- Status: Unverified

### S-05 (Pattern 05: Trust Boundary Crossing)

Due to VM execution over program bytes supplied through learner-controlled draft path, an attacker can act on router execution behavior via `openExecutionWindow()` + `executeExecutionSlice()` and impact `amountOut` extraction from maker liquidity.

- EntryPoint: `commitProgramDraft()` -> `openExecutionWindow()` -> `executeExecutionSlice()` (`VentusProgramArena.sol:464-492`, `537-629`)
- Evidence: router evaluates stored program with control opcodes and fee instructions (`VentusRouter.sol:271-393`)
- Status: Unverified

### S-06 (Pattern 01: Actor -> Entity -> Asset)

Due to open `VentusRouter.swap()` on any active order, an unauthorized external actor can act on programmable order fills via `swap(orderId, fills)` and impact `filledOutByOrder` and maker virtual balance depletion.

- EntryPoint: `VentusRouter.swap()` (`VentusRouter.sol:193-228`)
- Evidence: no caller restriction besides order validity/active state (`VentusRouter.sol:199-202`, `207-219`)
- Status: Unverified

### S-07 (Pattern 04: Control / Status Conflict)

Due to output transfer occurring before input transfer in router settlement, an unauthorized actor can act on swap settlement ordering via `VentusRouter.swap()` and impact temporary asset transfer assumptions if token behavior is non-standard or reentrant.

- EntryPoint: `VentusRouter.swap()` (`VentusRouter.sol:217-219`, `230-269`)
- Evidence: `_transferOut` is called before `_transferIn` (`VentusRouter.sol:217-219`)
- Status: Unverified

## Quarantine

### Q-01 - Program validation bypass by internal helper override

- Issue: If `_validateProgram` could be bypassed/overridden, malformed opcodes might reach router VM.
- Reason for quarantine: No reachable external entrypoint to bypass `_validateProgram` in current source; all program commits call it internally before order update.
- Revisit if: Additional proxy/upgrade or inherited override path appears outside current `source/` set.

