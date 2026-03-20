# Initial Observations: upside-4-afterimage-transit

## File Structure

```
source/
├── Challenge.sol              ← CTF entry point; isSolved() check
├── IChallenge.sol             ← Interface defining learner lifecycle
├── BaseChallenge.sol          ← Abstract lifecycle: register/initialize/solve
├── AfterimageTransit.sol      ← Main challenge; deploys factory modules; _verify()
├── AfterimageFactory.sol      ← Deploys wakeModule + shadeModule + Bundle per learner
├── AfterimageReturndata.sol   ← "wakeModule" – returndata cap/copy state machine
├── AfterimageTransient.sol    ← "shadeModule" – EIP-1153 transient storage state machine
├── AfterimageBundle.sol       ← Aggregates both modules; final routeAnchor() verification
├── AfterimageHarness.sol      ← Low-level TSTORE/TLOAD helper for transient module
├── AfterimageOracle.sol       ← Bounded + Oversize blob oracles (access-gated)
├── AfterimageRoute.sol        ← Base modifier: learnerRouteOnly (tx.origin + contract check)
└── AfterimageInterfaces.sol   ← IAfterimageReturndata + IAfterimageTransient interfaces
```

## Contract Roles

| Contract | Role |
|----------|------|
| `Challenge` | CTF shell; wraps `AfterimageTransit`; `register()` is the entry; `isSolved()` checks `solvedByLearner` |
| `BaseChallenge` | Learner lifecycle: `registerLearner()`, `initializeLearner()`, `solve()` – all use `tx.origin` |
| `AfterimageTransit` | Deploys per-learner modules via `AfterimageFactory`; `_verify()` delegates to `AfterimageBundle.routeAnchor()` |
| `AfterimageFactory` | Deploys `AfterimageReturndata` (wakeModule), `AfterimageTransient` (shadeModule), two Oracles, `AfterimageBundle`; links all together |
| `AfterimageReturndata` | "wakeModule" – 5-step state machine: `liftVeil → tasteWake → windSpool → sipSpool → lacquerSpool`. Probes oracle returndata against a cap limit |
| `AfterimageTransient` | "shadeModule" – 6-step state machine: `tieRibbon → pressGlass → echoGlass → pinLantern → snuffLantern → nameNight`. Verifies EIP-1153 transient storage behavior via AfterimageHarness |
| `AfterimageBundle` | Verifier; `routeAnchor(learner)` returns non-zero only if all 5 sub-anchors pass (entry, participant, returndata, transient, coupling) |
| `AfterimageHarness` | Thin wrapper around `tstore`/`tload`; used by shadeModule to verify transient storage sticky/rollback/settle semantics |
| `AfterimageOracleBounded` | Returns deterministic blob for `captureWindow` words; only bound labs can call |
| `AfterimageOracleOversize` | Returns deterministic blob for 128 words; also computes fingerprint; only bound labs can call |
| `AfterimageRoute` | Base for Returndata and Transient; `learnerRouteOnly` requires `tx.origin == learner`, `msg.sender ≠ tx.origin`, `msg.sender.code.length > 0` |

## Success Condition

`Challenge.isSolved()` at `Challenge.sol:17`:
```solidity
return challenger != address(0) && solvedByLearner[challenger];
```

`solvedByLearner[challenger]` is set in `BaseChallenge.solve()` (`BaseChallenge.sol:45`) when `_verify()` returns true.

`_verify()` (`AfterimageTransit.sol:41`) calls:
```solidity
AfterimageBundle(bundle).routeAnchor(learner) != bytes32(0)
```

`routeAnchor()` (`AfterimageBundle.sol:21`) returns non-zero only if ALL five anchors are non-zero:
1. `_entryAnchor(usher)` — usher address has deployed bytecode
2. `_participantAnchor(learner, usher)` — learner matches both modules; usher is consistent across both
3. `_returndataAnchor()` — all returndata state machine flags satisfied
4. `_transientAnchor()` — all transient state machine flags satisfied (nonce ≥ 6, successMask == 0x0F)
5. `_couplingAnchor()` — cross-module hash binding is non-zero

## Learner Registration Flow

1. Attacker EOA calls `Challenge.register()` directly
   - `challenger = tx.origin` (EOA address)
   - `this.registerLearner()` → `registeredByLearner[tx.origin] = true`
   - `this.initializeLearner()` → generates `seed`, calls `_init(learner, seed)`
   - `_init()` deploys modules via `AfterimageFactory.deploy(learner, seed)`

2. Factory deploys (in `AfterimageFactory.deploy`):
   - `AfterimageReturndata` → initialized with learner, seed, both oracles
   - `AfterimageTransient` → initialized with learner, seed; creates `AfterimageHarness`
   - Links: `returndataTarget.linkShade(transient)`, `transientTarget.linkWake(returndata)`
   - Binds both labs to both oracles
   - Deploys `AfterimageBundle(learner, wakeModule, shadeModule)`
   - Stores addresses in `returndataByLearner`, `transientByLearner`, `bundleByLearner`

## Access Control: `learnerRouteOnly`

All state-mutating functions in both modules use `learnerRouteOnly` (`AfterimageRoute.sol:11`):
```solidity
if (tx.origin != learner) revert LearnerOriginOnly(learner, tx.origin);
if (msg.sender == tx.origin || msg.sender.code.length == 0) revert Accessgrant();
```

**Implication**: Every call to the modules must originate from the registered EOA (`tx.origin == learner`) BUT must pass through a deployed contract (`msg.sender` must have code and differ from `tx.origin`). The attacker must deploy a **helper contract (usher)** to call these functions.

## Usher Binding: `_bindOperator()`

Both modules implement `_bindOperator()` (`AfterimageReturndata.sol:231`, `AfterimageTransient.sol:176`):
```solidity
if (usher == address(0)) {
    usher = msg.sender;
    ribbonRoute = keccak256(abi.encodePacked(seed, learner, msg.sender, "AFTER_ROUTE")); // or "TRANSIENT_ROUTE"
    return;
}
if (usher != msg.sender) revert OperatorMismatch(usher, msg.sender);
```

The first contract to call any function on each module becomes that module's `usher`. `AfterimageBundle._participantAnchor()` (`AfterimageBundle.sol:47`) requires **both modules share the exact same usher**. Therefore, the attacker's single helper contract must be the first caller on BOTH modules.

## Required Call Sequence (Interleaved)

The state machines have cross-dependencies that dictate a specific interleaved ordering:

| Step | Call | Module | Requires |
|------|------|--------|----------|
| 1 | `tieRibbon(binder, ticket)` | Transient | First call; binds usher |
| 2 | `liftVeil(memo, ticket)` | Returndata | First call; binds same usher; sets `veilGlyph` |
| 3 | `pressGlass(receipt)` | Transient | `veilGlyph` on Returndata; TSTORE sticky test |
| 4 | `tasteWake(words, receipt)` | Returndata | `veilGlyph` set; oversize oracle cap-revert; sets `surveyCommit`, `sawCapRevert` |
| 5 | `echoGlass(memo, ticket)` | Transient | `glassMark` set (step 3) + `surveyCommit` (step 4); TSTORE rollback test |
| 6 | `pinLantern(memo, ticket)` | Transient | `sawVelvet` (step 3) + `heardEcho` (step 5); sets `lanternPinned` |
| 7 | `windSpool(words, memo, ticket)` | Returndata | `sawCapRevert` + `surveyCommit` + `transient_.sawVelvet()`; sets `spoolGlyph` |
| 8 | `sipSpool(receipt)` | Returndata | `spoolGlyph` set; executes bounded copy; sets `stagedCopyHash` |
| 9 | `snuffLantern(receipt)` | Transient | `lanternPinned` + `spoolGlyph` (after sipSpool update); TSTORE settle test |
| 10 | `lacquerSpool(receipt)` | Returndata | `stagedCopyHash` + `lanternPinned`; verifies hash/size match; sets `lacquerMark` |
| 11 | `nameNight(receipt)` | Transient | `successMask == 0x0F` + `lacquerMark` set; sets `nightMark` |
| 12 | `solve()` | Challenge | All state complete; triggers `_verify()` → `routeAnchor()` |

## Returndata Cap Mechanism

- `cap = 0x400 = 1024 bytes` (`AfterimageReturndata.sol:15`)
- `oversizeWords = 128` (128 × 32 = 4096 bytes > cap)
- `captureWindow = (oversizeFp % 7) + 2` (2–8 words, 64–256 bytes ≤ cap)

`tasteWake()` (`AfterimageReturndata.sol:85`) internally calls `relayBounce()` via self-call. `relayBounce()` invokes the oversize oracle (128 words = 4096 bytes), which exceeds `cap`. The inline assembly reverts: `if gt(size, cap_) { revert(0, 0) }`. This sets `sawCapRevert = true`.

`sipSpool()` calls `_boundedCopy()` with `captureWindow` words (≤ cap). The oracle returns the same deterministic blob as when the `spoolHash` was calculated during initialization. Hash equality verified in `lacquerSpool()`.

## EIP-1153 Transient Storage Tests (AfterimageHarness)

| Function | What It Tests | Method |
|----------|---------------|--------|
| `pressGlass` | TSTORE write is readable within transaction | `openDraft()` → `draftOpen()` → `clearDraft()`; requires `locked == true` |
| `echoGlass` | TSTORE is rolled back on revert | `openThenAbort()` reverts; `draftOpen()` reads 0 after; requires `!ok && !lockedAfterRevert` |
| `pinLantern` | TSTORE write + clear works cleanly | `openDraft()` → `draftOpen()` → `clearDraft()`; same as pressGlass |
| `snuffLantern` | TSTORE settle (write then clear in same call) | `openThenSettle()` writes 1 then 0; `draftOpen()` reads 0; requires `!draftOpen()` |

Note: `draftOpen()` (`AfterimageHarness.sol:38`) is gated by `require(msg.sender == _observer)` where `_observer` is the AfterimageTransient address. Prevents external reads. `openDraft()` / `clearDraft()` have no access control — but transient storage (`tstore`) is per-contract and per-transaction, so external manipulation between calls within the same tx is impossible.

## Key Observations / Initial Hypotheses

1. **No traditional vulnerability** — There is no missing access control, reentrancy, or price oracle manipulation. The challenge is a **multi-step protocol puzzle** requiring correct computation of all ticket/memo/receipt hashes.

2. **Single usher constraint** — The attacker's helper contract must be the first caller on both `AfterimageReturndata` and `AfterimageTransient`. The Bundle verifies `returndata_.usher() == transient_.usher()` via `_participantAnchor()`.

3. **All hash values are deterministic** — Every memo, ticket, and receipt value is derived from seeds, learner address, usher address, prior hashes, and string labels. Once the usher address is known (attacker's contract), all values can be pre-computed off-chain.

4. **nonce tracking** — Transient module nonce must reach exactly 6 (`_transientAnchor()` checks `nonce < 6`). Each step increments nonce by 1.

5. **successMask must be 0x0F** — Bits: `0x01` (pressGlass), `0x02` (echoGlass), `0x04` (pinLantern), `0x08` (snuffLantern). All 4 flags must be set.

6. **Both oracle BoundedCaptureCount and oversizeProbeCount must be ≥ 1** — Checked in `_returndataAnchor()`.

7. **spoolHash consistency** — `copiedReturndataHash` must equal `spoolHash` set during `initialize()`. The bounded oracle and the initialization `_buildBlob()` produce identical output for same (words, seed) input. The `expectedReturndataSize` accounts for `abi.encode()` overhead.
