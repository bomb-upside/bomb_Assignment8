# FP / TP Triage: upside-4-afterimage-transit

## Classification Table

| # | Scenario | Classification | Primary Evidence | Notes |
|---|----------|----------------|-----------------|-------|
| 1 | S-01: Protocol navigation — full state machine | TP | Static path trace (all 12 steps, all checks verified) | Sole solve path; airtight logical proof |
| 2 | S-02: Usher slot hijack | FP | `AfterimageRoute.sol:L24` — `tx.origin == learner` gate | Racing contract's origin ≠ learner; blocked |
| 3 | S-03: Forced harness state via external call | FP | `AfterimageHarness.sol:L12-35` + EIP-1153 spec | Cross-tx transient interference is impossible |
| 4 | S-04: Oracle blob manipulation | FP | `AfterimageOracle.sol:L21` — `boundLab[msg.sender]` gate | No external entry point; factory is sole controller |
| 5 | S-05: Re-initialization of AfterimageReturndata | FP | `AfterimageRoute.sol:L16-19` + `AfterimageFactory.sol:L22-23` | Atomic deployment closes window; write-once guard as backstop |
| 6 | S-06: linkShade / linkWake front-run | FP | `AfterimageReturndata.sol:L65-66`, `AfterimageTransient.sol:L41-44` | Atomic deployment; zero-address write-once guard as backstop |
| 7 | S-07: Different usher per module | FP | `AfterimageBundle.sol:L54` — usher cross-check returns `bytes32(0)` | Design constraint; split ushers block solve |
| 8 | Q-01: Oracle fingerprint forgery | FP | `AfterimageOracle.sol:L47-49` — `boundLab` gate on `fingerprint()` | No callable entry point for external attacker |
| 9 | Q-02: solve() without full state | FP | `AfterimageBundle.sol:L83-105` — 5 independent anchor checks | No anchor sub-function returns non-zero on zero-state |

---

## TP Details

### S-01 — Protocol Navigation: Full State Machine Completion

**Entry point**: `Challenge.register()` → 11 `learnerRouteOnly` module calls via usher contract → `Challenge.solve()`

**Path**: EOA registers → seed computed deterministically → attacker deploys usher contract → usher calls all 11 entry points in correct interleaved order → EOA calls `solve()`

**TP Confirmation Checklist**:
- [x] **Entry point callable by attacker**: `Challenge.register()` has no caller whitelist (`Challenge.sol:L10`); all `learnerRouteOnly` functions require `tx.origin == learner` (attacker IS the learner after registration), `msg.sender.code.length > 0` (usher contract satisfies this), `msg.sender != tx.origin` (usher contract ≠ EOA). `AfterimageRoute.sol:L22-26`.
- [x] **Logical proof is airtight**: All memo/ticket/receipt values are deterministic keccak256 computations over public inputs (`seed`, `learner`, `usher`). Seed is `keccak256(chainid, address(Challenge), tx.origin, "AfterimageTransit")` — fully predictable before sending any transaction (`BaseChallenge.sol:L66`). Every check in every step is satisfiable with pre-computed inputs (full 12-step trace in `static-findings.md`).
- [x] **Impact is concrete**: `solvedByLearner[challenger] = true` set in `BaseChallenge.sol:L45-47`.
- [x] **Impact reaches `isSolved()`**: `Challenge.isSolved()` returns `true` iff `challenger != address(0) && solvedByLearner[challenger]`. `Challenge.sol:L17-19`. Both conditions satisfied after S-01.
- [x] **No blocking condition remains**: All 5 sub-anchors in `routeAnchor()` pass when all 11 steps execute correctly: `_entryAnchor` (`AfterimageBundle.sol:L41-45`), `_participantAnchor` (`L47-56`), `_returndataAnchor` (`L58-81`), `_transientAnchor` (`L83-105`), `_couplingAnchor` (`L107-129`). No unaddressed require or modifier.

**Key static evidence per step**:

| Step | Function | Satisfiability | File:Line |
|------|----------|---------------|-----------|
| 1 | `tieRibbon` | `learnerRouteOnly` ✓; binder/ticket computable from seed+usher | `AfterimageTransient.sol:L46-59` |
| 2 | `liftVeil` | `learnerRouteOnly` ✓; memo/ticket computable; usher locked same address | `AfterimageReturndata.sol:L70-83` |
| 3 | `pressGlass` | receipt incorporates `veilGlyph` (now non-zero); TSTORE sticky test passes | `AfterimageTransient.sol:L61-80` |
| 4 | `tasteWake` | oversize probe: 128 words → ~4160 bytes > cap 1024; assembly revert sets `sawCapRevert` | `AfterimageReturndata.sol:L98-106`, `L203-204` |
| 5 | `echoGlass` | `openThenAbort()` reverts; transient rolls back; `draftOpen()` returns 0 | `AfterimageTransient.sol:L82-106` |
| 6 | `pinLantern` | receipt uses `wakeFingerprint` (computable from seed); TSTORE sticky test | `AfterimageTransient.sol:L108-134` |
| 7 | `windSpool` | `captureWindow = (uint256(oversizeFp) % 7) + 2`; fully computable from seed | `AfterimageReturndata.sol:L109-134` |
| 8 | `sipSpool` | bounded oracle returns ≤1024 bytes (2–8 words); hash stored as `stagedCopyHash` | `AfterimageReturndata.sol:L136-150` |
| 9 | `snuffLantern` | `openThenSettle()` sets then clears TSTORE; `draftOpen()` returns 0 | `AfterimageTransient.sol:L136-154` |
| 10 | `lacquerSpool` | `copiedReturndataHash == spoolHash` — identical `_buildBlob(words, seed)` on both sides | `AfterimageReturndata.sol:L170-173` |
| 11 | `nameNight` | `successMask == 0x0F` ✓; `lanternSnuffed` ✓; `copiedReturndataHash != 0` ✓ | `AfterimageTransient.sol:L156-174` |
| 12 | `solve()` | all 5 bundle anchors pass; `solvedByLearner` set | `BaseChallenge.sol:L40-51` |

---

## FP Details

### S-02 — Usher Slot Hijack

**Claimed risk**: Racing contract locks `usher` to a different address before the legitimate learner's usher contract.

**Blocking reason**: `learnerRouteOnly` modifier at `AfterimageRoute.sol:L22-26` requires `tx.origin == learner`. A racing contract controlled by a different EOA would fail the `tx.origin` check with `LearnerOriginOnly` revert. Only the registered EOA can originate calls that pass the gate; no third party can trigger the bind.

**Status**: FP — discard.

---

### S-03 — Forced Harness State via External Call

**Claimed risk**: Attacker calls `harness.openDraft()` or `harness.clearDraft()` (no access control — `AfterimageHarness.sol:L12,L18`) to corrupt TSTORE state before `pressGlass()` reads it.

**Blocking reason**: EIP-1153 (transient storage) resets all TSTORE slots to zero at the start of every new transaction. Any TSTORE written in transaction A has no effect on TLOAD in transaction B. Within a single transaction Solidity execution is sequential and cannot be interrupted by an external actor. Evidence: `AfterimageHarness.sol:L12-35`.

**Status**: FP — discard.

---

### S-04 — Oracle Blob Manipulation

**Claimed risk**: Attacker injects a crafted oracle response via `blobWords()` to force `copiedReturndataHash` to match `spoolHash`.

**Blocking reason**: `AfterimageOracleOversize.blobWords()` and `AfterimageOracleBounded.blobWords()` both check `if (!boundLab[msg.sender]) revert BadCaller()` (`AfterimageOracle.sol:L21`). `bindLab()` is restricted to `controller` (immutable factory address) (`AfterimageOracle.sol:L15-17`). No path exists for an external attacker to become a bound lab.

**Status**: FP — discard.

---

### S-05 — Re-initialization of AfterimageReturndata

**Claimed risk**: Attacker calls `AfterimageReturndata.initialize()` before factory to set a malicious learner address.

**Blocking reason**: `AfterimageFactory.deploy()` deploys the contract and calls `initialize()` in consecutive statements within the same transaction (`AfterimageFactory.sol:L22-23`). No external transaction can interpose between EVM instructions in the same transaction. Additionally, `_initializeRoute()` sets `routeInitialized = true` on first call; any second call reverts with `Accessgrant()` (`AfterimageRoute.sol:L16-19`).

**Status**: FP — discard.

---

### S-06 — linkShade / linkWake Front-Run

**Claimed risk**: Attacker calls `linkShade()` or `linkWake()` before factory to bind a malicious module address.

**Blocking reason**: Both `linkShade()` and `linkWake()` are called by the factory in the same `deploy()` transaction as contract creation. Atomic single-transaction execution prevents any external interposition. Additionally, both functions enforce a zero-address write-once guard: `if (shadeModule != address(0)) revert TransientAlreadyBound()` (`AfterimageReturndata.sol:L65-66`); equivalent for `linkWake` (`AfterimageTransient.sol:L41-44`).

**Status**: FP — discard.

---

### S-07 — Different Usher Contracts for Each Module

**Claimed risk**: Using `contractA` as usher for Transient and `contractB` as usher for Returndata somehow bypasses a check or creates a wedge.

**Blocking reason**: `AfterimageBundle._participantAnchor()` reads `usher = IAfterimageReturndata(wakeModule).usher()` and asserts `transient_.usher() == usher` (`AfterimageBundle.sol:L54`). A mismatch returns `bytes32(0)`, making `routeAnchor()` return `bytes32(0)` and `solve()` fail. This is a protocol requirement the attacker must satisfy, not an exploitable condition. Attacker must use a single contract as usher for both modules.

**Status**: FP — design constraint, no exploit path.

---

### Q-01 — Oracle Fingerprint Forgery

**Claimed risk**: Attacker calls `oversizeOracle.fingerprint()` with crafted inputs to produce a hash matching `wakeFingerprint`.

**Blocking reason**: `AfterimageOracleOversize.fingerprint()` is gated by `boundLab[msg.sender]` (`AfterimageOracle.sol:L47-49`). Only the Returndata lab bound by factory can call this function. No external entry point exists for an attacker to invoke `fingerprint()`.

**Status**: FP — discard.

---

### Q-02 — solve() Called Without Full State Completion

**Claimed risk**: `routeAnchor()` returns non-zero before all protocol steps complete.

**Blocking reason**: `_transientAnchor()` requires 7 independent conditions: `nonce >= 6`, `sawVelvet`, `heardEcho`, `lanternPinned`, `lanternSnuffed`, `successMask == 0x0F`, `nightMark != 0` (`AfterimageBundle.sol:L83-105`). `_returndataAnchor()` requires 6 independent conditions: `sawCapRevert`, `probeCount > 0`, `fp == wakeFingerprint`, `copiedHash == spoolHash`, `size == expectedSize`, `lacquerMark != 0` (`AfterimageBundle.sol:L58-81`). No single function satisfies all simultaneously. Hash pre-image resistance prevents commitment forgery.

**Status**: FP — discard.

---

## Exploit Strategy

### Option A: Single exploit via S-01 (Full Protocol Execution)

S-01 alone satisfies all 5 `routeAnchor()` sub-anchors → `routeAnchor()` returns non-zero → `_verify()` returns `true` → `solvedByLearner[challenger] = true` → `isSolved()` returns `true`.

**Impact**: sufficient — directly sets the win condition.
**Complexity**: moderate — 12 sequential transactions (or batched usher contract), with all commitment values pre-computed off-chain from `seed` and `usher` address.
**Blocking conditions**: none remaining.

**Decision**: Use Option A. There are no other TPs to chain. No shortcut paths exist. Chaining is not applicable.

**Pre-computation inputs required**:
- `chainId`, `address(Challenge)`, `learner` (EOA) → compute `seed` (`BaseChallenge.sol:L66`)
- `address(usherContract)` (deterministic via `CREATE` with known nonce) → compute all route/memo/ticket/receipt values
- `captureWindow = (uint256(keccak256("AFTER_OVERSIZE_FP", 128, seed)) % 7) + 2` → determine bounded oracle word count

**Proceed to**: Phase 4 / Skill 6 with S-01.
