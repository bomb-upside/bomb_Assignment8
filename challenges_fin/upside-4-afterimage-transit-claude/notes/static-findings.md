# Static Findings: upside-4-afterimage-transit

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | All `learnerRouteOnly` entry points | AfterimageReturndata, AfterimageTransient | Fully deterministic commitment scheme — all memo/ticket/receipt values computable from public state (seed, learner, usher address) | AfterimageReturndata.sol:L54-63, AfterimageReturndata.sol:L74-82, AfterimageTransient.sol:L50-58 | S-01 | **Confirmed — intended solve path** |
| 2 | `deploy()` | AfterimageFactory | `external` with no caller access control; any address can create orphaned module sets | AfterimageFactory.sol:L18-20 | — | No impact — returned addresses not stored in Challenge state |
| 3 | `openDraft()`, `clearDraft()`, `openThenAbort()`, `openThenSettle()` | AfterimageHarness | No caller access control; callable by anyone | AfterimageHarness.sol:L12,L18,L25,L32 | S-03 | FP — EIP-1153 transient storage resets per-transaction; cross-tx interference impossible |
| 4 | `initialize()` | AfterimageReturndata | No caller access control; only `_initializeRoute()` write-once guard | AfterimageReturndata.sol:L46-63, AfterimageRoute.sol:L16-19 | S-05 | FP — called atomically inside `AfterimageFactory.deploy()`; no external window |
| 5 | `linkShade()`, `linkWake()` | AfterimageReturndata, AfterimageTransient | No caller access control; only zero-address write-once guard | AfterimageReturndata.sol:L65-68, AfterimageTransient.sol:L41-44 | S-06 | FP — both set atomically in same deploy transaction |
| 6 | `pressGlass()` | AfterimageTransient | Receipt incorporates `wakeModule.veilGlyph()` but no explicit require `veilGlyph != 0`; can execute before `liftVeil` with receipt computed against zero | AfterimageTransient.sol:L65-68 | S-01 | Ordering relaxation — not exploitable; `windSpool` still requires `surveyCommit != 0` which requires `liftVeil` |
| 7 | `_generate()` | BaseChallenge | Seed is `keccak256(chainid, address(this), learner, problemName())` — fully predictable, no on-chain entropy | BaseChallenge.sol:L66 | S-01 | Intentional CTF design — enables off-chain computation of all commitment values |

---

## Entry Point List

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| `register()` | Challenge | external | `this.registerLearner()`, `this.initializeLearner()` | none (`challenger == address(0)` guard) |
| `isSolved()` | Challenge | external view | none | none |
| `registerLearner()` | BaseChallenge | external virtual | none | none (tx.origin-based) |
| `initializeLearner()` | BaseChallenge | external virtual | `_init()` → `factory.deploy()` | registered learner only (mapping check) |
| `solve()` | BaseChallenge | external virtual | `_verify()` → `bundle.routeAnchor()` | registered + initialized learner only |
| `isSolved(address)` | BaseChallenge | external view | none | none |
| `deploy()` | AfterimageFactory | external | creates 5 contracts | **none** |
| `initialize()` | AfterimageReturndata | external | `_initializeRoute()` write-once | write-once only (no explicit caller check) |
| `linkShade(address)` | AfterimageReturndata | external | none | write-once zero-address guard only |
| `liftVeil(bytes32, bytes32)` | AfterimageReturndata | external | reads `shadeModule` state | `learnerRouteOnly` |
| `tasteWake(uint256, bytes32)` | AfterimageReturndata | external | `address(this).call(relayBounce)` → `oversizeOracle.blobWords()` | `learnerRouteOnly` |
| `windSpool(uint256, bytes32, bytes32)` | AfterimageReturndata | external | `shadeModule.sawVelvet()`, `.ribbonKnot()`, `.successMask()` | `learnerRouteOnly` |
| `sipSpool(bytes32)` | AfterimageReturndata | external | `boundedOracle.blobWords()` via `_boundedCopy()` | `learnerRouteOnly` |
| `lacquerSpool(bytes32)` | AfterimageReturndata | external | `shadeModule.lanternPinned()`, `.lanternMark()`, `.successMask()` | `learnerRouteOnly` |
| `relayBounce(uint8, uint256)` | AfterimageReturndata | external | `oversizeOracle.blobWords()` | `msg.sender == address(this)` only |
| `linkWake(address)` | AfterimageTransient | external | none | write-once zero-address guard only |
| `tieRibbon(bytes32, bytes32)` | AfterimageTransient | external | none | `learnerRouteOnly` |
| `pressGlass(bytes32)` | AfterimageTransient | external | `harness.openDraft/draftOpen/clearDraft`, `wakeModule.veilGlyph()` | `learnerRouteOnly` |
| `echoGlass(bytes32, bytes32)` | AfterimageTransient | external | `address(harness).call(openThenAbort)`, `harness.draftOpen()`, `wakeModule.surveyCommit()` | `learnerRouteOnly` |
| `pinLantern(bytes32, bytes32)` | AfterimageTransient | external | `harness.openDraft/draftOpen/clearDraft`, `wakeModule.wakeFingerprint()` | `learnerRouteOnly` |
| `snuffLantern(bytes32)` | AfterimageTransient | external | `harness.openThenSettle()`, `harness.draftOpen()`, `wakeModule.spoolGlyph()` | `learnerRouteOnly` |
| `nameNight(bytes32)` | AfterimageTransient | external | `wakeModule.copiedReturndataHash()`, `.lacquerMark()`, `.copiedReturndataSize()` | `learnerRouteOnly` |
| `routeAnchor(address)` | AfterimageBundle | external view | reads both modules (5 sub-anchors) | none (view only) |
| `components()` | AfterimageBundle | external view | none | none |
| `openDraft()` | AfterimageHarness | external | TSTORE | **none** |
| `clearDraft()` | AfterimageHarness | external | TSTORE | **none** |
| `openThenAbort()` | AfterimageHarness | external | TSTORE + revert | **none** |
| `openThenSettle()` | AfterimageHarness | external | TSTORE twice | **none** |
| `draftOpen()` | AfterimageHarness | external view | TLOAD | `require(msg.sender == _observer)` |
| `bindLab(address)` | OracleBounded / OracleOversize | external | none | `controller` only |
| `blobWords(uint256, bytes32)` | OracleBounded / OracleOversize | external view | none | `boundLab[msg.sender]` |
| `fingerprint(uint256, bytes32)` | OracleOversize | external view | none | `boundLab[msg.sender]` |

---

## End-to-End Path Traces

### S-01: Protocol Navigation — Full State Machine Completion

**Precondition analysis:**

The seed is computed at registration time and is fully deterministic:
```
seed = keccak256(abi.encodePacked(block.chainid, address(Challenge), tx.origin, "AfterimageTransit"))
```
— `BaseChallenge.sol:L66`. Given `seed`, `learner` (EOA), and `usher` (attacker's contract address),
all memo/ticket/receipt values are computable off-chain before any transaction is sent.

**Full path:**

```
Step 0 — Register and initialize (EOA calls directly)
  EOA calls Challenge.register()
  → Challenge.sol:L10  — require(challenger == address(0)) ✓ (first caller)
  → Challenge.sol:L11  — challenger = tx.origin (EOA)
  → Challenge.sol:L13  — this.registerLearner() → registeredByLearner[EOA] = true
  → Challenge.sol:L14  — this.initializeLearner()
      → seed = keccak256(chainid, Challenge, EOA, "AfterimageTransit")
      → AfterimageFactory.deploy(EOA, seed) — creates wakeModule, shadeModule, bundle
      → addresses stored in returndataByLearner[EOA], transientByLearner[EOA], bundleByLearner[EOA]
                                                                    [AfterimageTransit.sol:L34-39]

Step 0b — Attacker deploys usher contract (knows its address before any module calls)
  Pre-compute ribbon routes:
    R_ribbonRoute = keccak256(seed, EOA, usher, "AFTER_ROUTE")      [AfterimageReturndata.sol:L234]
    T_ribbonRoute = keccak256(seed, EOA, usher, "TRANSIENT_ROUTE")  [AfterimageTransient.sol:L179]

Step 1 — tieRibbon (AfterimageTransient)
  Usher calls AfterimageTransient.tieRibbon(binder, ticket)
  → learnerRouteOnly: tx.origin == EOA ✓, msg.sender == usher (code.length > 0) ✓
                                                                    [AfterimageRoute.sol:L22-26]
  → _bindOperator(): usher = msg.sender; T_ribbonRoute set          [AfterimageTransient.sol:L176-180]
  → expectedBinder = keccak256(T_ribbonRoute, seed, usher, "TRANSIENT_BIND")
  → expectedTicket = keccak256(seed, EOA, usher, T_ribbonRoute, binder, 1, "TRANSIENT_BIND")
  → nonce = 1; ribbonKnot = keccak256(T_ribbonRoute, binder, ticket, 1, shadeModule)
                                                                    [AfterimageTransient.sol:L46-59]

Step 2 — liftVeil (AfterimageReturndata)
  Usher calls AfterimageReturndata.liftVeil(memo, ticket)
  → learnerRouteOnly ✓; _bindOperator(): usher = msg.sender; R_ribbonRoute set
  → expectedMemo   = keccak256(R_ribbonRoute, seed, usher, "AFTER_SURVEY_OPEN")
  → expectedTicket = keccak256(seed, EOA, usher, R_ribbonRoute, memo, 1, "AFTER_SURVEY_OPEN")
  → veilGlyph = keccak256(R_ribbonRoute, memo, ticket, usher, wakeModule)
                                                                    [AfterimageReturndata.sol:L70-83]

Step 3 — pressGlass (AfterimageTransient)
  Usher calls AfterimageTransient.pressGlass(receipt)
  → learnerRouteOnly ✓; _bindOperator(): usher already set, matches ✓
  → expectedReceipt = keccak256(ribbonKnot, veilGlyph, usher, shadeModule, "HOLD_DRAFT")
      (veilGlyph now non-zero, read from wakeModule)
  → harness.openDraft()  → TSTORE(0, 1)                            [AfterimageHarness.sol:L12-16]
  → harness.draftOpen()  → TLOAD(0) == 1 → locked = true ✓
  → harness.clearDraft() → TSTORE(0, 0)
  → sawVelvet = true; successMask |= 0x01; nonce = 2; glassMark set [AfterimageTransient.sol:L61-80]

Step 4 — tasteWake (AfterimageReturndata)
  Usher calls AfterimageReturndata.tasteWake(128, receipt)
  → veilGlyph != 0 ✓; surveyCommit == 0 ✓; words == oversizeWords(128) ✓
  → expectedReceipt = keccak256(veilGlyph, 128, usher, wakeModule, "AFTER_OVERSIZE")
  → oversizeProbeCount = 1
  → fp = oversizeOracle.fingerprint(128, seed)
       = keccak256("AFTER_OVERSIZE_FP", 128, seed)                  [AfterimageOracle.sol:L57-59]
       == wakeFingerprint (computed identically in initialize())     [AfterimageReturndata.sol:L54]
  → address(this).call(relayBounce(1, 128))                        [AfterimageReturndata.sol:L98]
      → relayBounce: msg.sender == address(this) ✓
      → oversizeOracle.blobWords(128, seed) succeeds → returns ABI-encoded bytes
          raw blob = 128 × 32 = 4096 bytes; ABI overhead → total ≈ 4160 bytes
      → assembly: 4160 > cap(1024) → revert(0, 0)                  [AfterimageReturndata.sol:L203-204]
      → outer call: ok = false
  → ok == false: sawCapRevert = true; fp == wakeFingerprint → no revert at L101 ✓
  → !sawCapRevert == false → no revert at L103 ✓
  → surveyCommit = keccak256(R_ribbonRoute, fp, receipt, usher, 1, true, 1024)
                                                                    [AfterimageReturndata.sol:L105-106]

Step 5 — echoGlass (AfterimageTransient)
  Usher calls AfterimageTransient.echoGlass(memo, ticket)
  → glassMark != 0 ✓; echoMark == 0 ✓
  → expectedMemo = keccak256(ribbonKnot, surveyCommit, successMask(0x01), "ROLLBACK_PROOF")
      (surveyCommit read from wakeModule — now non-zero)
  → expectedTicket = keccak256(seed, EOA, usher, T_ribbonRoute, memo, ribbonKnot, 0x01, 3, "ROLLBACK_PROOF")
  → address(harness).call(openThenAbort())
      → TSTORE(0, 1) then revert("LOCKED_REVERT")                   [AfterimageHarness.sol:L18-23]
      → ok = false ✓
  → harness.draftOpen() → TLOAD(0) — transient storage rolled back → 0 → locked = false ✓
  → ok || lockedAfterRevert = false → no revert ✓
  → heardEcho = true; successMask |= 0x02; nonce = 3; echoMark set  [AfterimageTransient.sol:L82-106]

Step 6 — pinLantern (AfterimageTransient)
  Usher calls AfterimageTransient.pinLantern(memo, ticket)
  → sawVelvet ✓; heardEcho ✓; !lanternPinned ✓; echoMark != 0 ✓
  → expectedMemo = keccak256(ribbonKnot, wakeFingerprint, successMask(0x03), "ARM_CLEANUP")
      (wakeFingerprint read from wakeModule — set during initialize())
  → expectedTicket = keccak256(seed, EOA, usher, T_ribbonRoute, memo, ribbonKnot, 0x03, 4, "ARM_CLEANUP")
  → harness.openDraft() → TSTORE(0,1); harness.draftOpen() → true ✓; harness.clearDraft()
  → lanternPinned = true; successMask |= 0x04; nonce = 4; lanternMark set
                                                                    [AfterimageTransient.sol:L108-134]

Step 7 — windSpool (AfterimageReturndata)
  Usher calls AfterimageReturndata.windSpool(words, memo, ticket)
  where words = captureWindow = (uint256(oversizeFp) % 7) + 2  (2–8, computable from seed)
  → sawCapRevert ✓; oversizeFp != 0 ✓; surveyCommit != 0 ✓; spoolGlyph == 0 ✓
  → shadeModule.sawVelvet() == true ✓                               [AfterimageReturndata.sol:L117-118]
  → expectedMemo = keccak256(surveyCommit, oversizeFp, ribbonKnot, 1024, words, "AFTER_ARM")
  → expectedTicket = keccak256(seed, EOA, usher, surveyCommit, words, memo, successMask(0x07), 1, "AFTER_ARM")
  → stagedCaptureWords = words
  → spoolGlyph = keccak256(surveyCommit, memo, ticket, words, usher, ribbonKnot)
                                                                    [AfterimageReturndata.sol:L109-134]

Step 8 — sipSpool (AfterimageReturndata)
  Usher calls AfterimageReturndata.sipSpool(receipt)
  → spoolGlyph != 0 ✓; stagedCaptureWords != 0 ✓; stagedCopyHash == 0 ✓
  → expectedReceipt = keccak256(spoolGlyph, stagedCaptureWords, usher, wakeModule, "AFTER_EXEC")
  → _boundedCopy(words):
      boundedOracle.blobWords(words, seed) → returns ABI-encoded blob
      assembly: size ≤ 1024 ✓ (2–8 words → ABI overhead + 64–256 bytes data ≤ 1024)
      returndatacopy copies blob into memory
  → stagedCopyHash = keccak256(out); spoolGlyph updated              [AfterimageReturndata.sol:L136-150]

Step 9 — snuffLantern (AfterimageTransient)
  Usher calls AfterimageTransient.snuffLantern(receipt)
  → lanternPinned ✓; !lanternSnuffed ✓
  → expectedReceipt = keccak256(ribbonKnot, spoolGlyph, successMask(0x07), usher, shadeModule, "EXECUTE_CLEANUP")
      (spoolGlyph read from wakeModule — post-sipSpool value)
  → harness.openThenSettle() → TSTORE(0,1) then TSTORE(0,0)         [AfterimageHarness.sol:L25-30]
  → harness.draftOpen() → TLOAD(0) == 0 → false ✓ (no revert)
  → lanternSnuffed = true; successMask |= 0x08; nonce = 5            [AfterimageTransient.sol:L136-154]

Step 10 — lacquerSpool (AfterimageReturndata)
  Usher calls AfterimageReturndata.lacquerSpool(receipt)
  → stagedCopyHash != 0 ✓; shadeModule.lanternPinned() == true ✓
  → expectedReceipt = keccak256(spoolGlyph, stagedCopyHash, stagedCopySize, lanternMark, usher, wakeModule, "AFTER_SEAL")
  → copiedReturndataHash = stagedCopyHash
  → copiedReturndataHash == spoolHash ✓
      (both are keccak256(abi.encode(_buildBlob(words, seed))) — identical computation)
                                                                    [AfterimageReturndata.sol:L170-173]
  → copiedReturndataSize == expectedReturndataSize ✓; size ≤ cap ✓
  → lacquerMark set; spoolGlyph updated; staged vars cleared         [AfterimageReturndata.sol:L152-192]

Step 11 — nameNight (AfterimageTransient)
  Usher calls AfterimageTransient.nameNight(receipt)
  → successMask == 0x0F ✓; lanternSnuffed ✓
  → copiedReturndataHash != 0 ✓; lacquerMark != 0 ✓
  → expectedReceipt = keccak256(ribbonKnot, lacquerMark, T_ribbonRoute, 6, "SEAL_LIFECYCLE")
  → nonce = 6; nightMark set; ribbonKnot updated                     [AfterimageTransient.sol:L156-174]

Step 12 — solve() (EOA calls directly)
  EOA calls Challenge.solve()
  → tx.origin == EOA == learner ✓; registered ✓; initialized ✓
  → _verify() → AfterimageBundle(bundle).routeAnchor(EOA)
      _entryAnchor(usher):      usher != 0 ✓; usher.code.length > 0 ✓  [AfterimageBundle.sol:L41-45]
      _participantAnchor:       expectedOrigin == learner ✓
                                both modules' usher == usher ✓          [AfterimageBundle.sol:L47-56]
      _returndataAnchor:        sawCapRevert ✓; probeCount > 0 ✓
                                fp == wakeFingerprint ✓
                                copiedHash == spoolHash ✓
                                size == expectedSize ✓; size ≤ cap ✓
                                lacquerMark != 0 ✓                      [AfterimageBundle.sol:L58-81]
      _transientAnchor:         nonce == 6 ✓; all 4 flags ✓
                                successMask == 0x0F ✓; nightMark != 0 ✓ [AfterimageBundle.sol:L83-105]
      _couplingAnchor:          both ribbonRoutes != 0 ✓
                                surveyCommit ✓; echoMark ✓; lanternMark ✓
                                spoolGlyph ✓; ribbonKnot ✓              [AfterimageBundle.sol:L107-129]
      → returns keccak256(5 anchors, 0x01) != bytes32(0) ✓
  → solvedByLearner[EOA] = true                                     [BaseChallenge.sol:L45-47]

Asset impact: solvedByLearner[challenger] = true → Challenge.isSolved() returns true
```

---

### S-02: Usher Slot Hijack

**Path attempt:**

```
Racing contract calls liftVeil() to lock usher before legitimate user:
→ learnerRouteOnly: tx.origin must == learner                 [AfterimageRoute.sol:L24]
→ Racing contract's tx.origin would be a different EOA
→ Blocked: LearnerOriginOnly revert
```

**Dead end** — `learnerRouteOnly` ties every module interaction to `tx.origin == learner`. Only the registered EOA can originate calls that pass the gate.

---

### S-03: Forced Harness State via External Call

**Path attempt:**

```
Tx A (attacker): harness.openDraft() → TSTORE(0, 1)  in transaction A
Tx B (usher):    pressGlass() → harness.draftOpen() → TLOAD(0) in transaction B
→ EIP-1153: transient storage is reset to zero at start of each new transaction
→ In Tx B, TSTORE(0) reads 0 regardless of Tx A
→ Blocked: cross-transaction transient interference is impossible
```

**Dead end** — EIP-1153 per-transaction isolation.

---

### S-04: Oracle Blob Manipulation

**Path attempt:**

```
Attacker calls oversizeOracle.blobWords() directly:
→ AfterimageOracleOversize.blobWords(): if (!boundLab[msg.sender]) revert BadCaller()
→ boundLab[attacker] == false
→ bindLab() requires msg.sender == controller (factory) — immutable   [AfterimageOracle.sol:L15-17]
→ Blocked: BadCaller() revert
```

**Dead end** — `boundLab` gate is irrevocable; factory is the sole controller.

---

### S-05: Re-initialization of AfterimageReturndata

**Path attempt:**

```
Attacker calls AfterimageReturndata.initialize() before factory:
→ AfterimageFactory.deploy():
    line 22: AfterimageReturndata returndataTarget = new AfterimageReturndata();
    line 23: returndataTarget.initialize(...)   ← same transaction, next statement
→ No external actor can interpose between deployment (line 22) and initialization (line 23)
→ Even if attempted: _initializeRoute() sets routeInitialized = true on first call
→ Second call: revert Accessgrant()                                [AfterimageRoute.sol:L17]
→ Blocked: atomic deployment
```

**Dead end** — single-transaction atomicity closes the initialization window.

---

### S-06: linkShade / linkWake Front-Run

**Path attempt:**

```
Attacker calls returndataTarget.linkShade(maliciousAddress) before factory:
→ AfterimageFactory.deploy():
    line 22-23: deploy + initialize
    line 27: returndataTarget.linkShade(address(transientTarget))  ← same tx
→ No external window between deployment and linkShade call
→ Even if attempted: if (shadeModule != address(0)) revert TransientAlreadyBound()
→ Blocked: atomic deployment                                       [AfterimageReturndata.sol:L65-66]
```

**Dead end** — same atomic deployment argument as S-05.

---

### S-07: Different Usher Contracts for Each Module

**Path attempt:**

```
contractA used for tieRibbon  → Transient.usher = contractA
contractB used for liftVeil   → Returndata.usher = contractB

AfterimageBundle._participantAnchor():
  usher = IAfterimageReturndata(wakeModule).usher() = contractB
  if (transient_.usher() != usher) return bytes32(0)               [AfterimageBundle.sol:L54]
  → transient_.usher() == contractA ≠ contractB → bytes32(0)
  → routeAnchor() returns bytes32(0) → _verify() returns false → solve() fails
```

**Dead end** — `_participantAnchor` enforces usher identity across both modules. Attacker must use a single contract as usher for both.

---

## Dead Ends

### `AfterimageFactory.deploy()` — no impact despite missing access control
Reason: Calling `deploy()` externally creates orphaned module instances not registered in `AfterimageTransit.returndataByLearner / transientByLearner / bundleByLearner`. `Challenge._verify()` reads `bundleByLearner[learner]` — only the factory-deployed bundle (bound during `initializeLearner`) is referenced.
Evidence: `AfterimageFactory.sol:L18-20`, `AfterimageTransit.sol:L42-51`

### `pressGlass()` before `liftVeil()` — ordering relaxation, not exploitable
Reason: `pressGlass` uses `wakeModule.veilGlyph()` in receipt computation but does not require it to be non-zero. A caller can compute the receipt with `veilGlyph = 0` and pass the check. However, `windSpool` requires `surveyCommit != 0` (`AfterimageReturndata.sol:L111`), and `tasteWake` (which sets `surveyCommit`) requires `veilGlyph != 0` (`AfterimageReturndata.sol:L87`). Therefore `liftVeil` must still be called before `windSpool`. The full protocol remains intact; only the relative ordering of steps 2 and 3 is relaxed.
Evidence: `AfterimageTransient.sol:L63-68`, `AfterimageReturndata.sol:L87`, `AfterimageReturndata.sol:L111-112`

### `AfterimageHarness` unprotected write functions — not exploitable
Reason: EIP-1153 transient storage is zeroed at the start of every transaction. External writes in a prior transaction have no effect on a subsequent transaction's transient state.
Evidence: `AfterimageHarness.sol:L12-35`

### Seed predictability — not a bypass, it is the solve mechanism
Reason: The seed being fully deterministic means an attacker can compute all memo/ticket/receipt values needed to drive the protocol. There is no path where seed knowledge bypasses any state machine step — each function still requires correctly executing the protocol in order.
Evidence: `BaseChallenge.sol:L66`, `AfterimageReturndata.sol:L54-63`

---

## `isSolved()` Reachability Confirmation

`Challenge.isSolved()` returns `true` iff `challenger != address(0) && solvedByLearner[challenger]`.

- `challenger` is set by `register()` — always non-zero after registration. `Challenge.sol:L11`
- `solvedByLearner[challenger] = true` is set in `BaseChallenge.solve()` when `_verify()` returns `true`. `BaseChallenge.sol:L45-47`
- `_verify()` returns `true` iff `AfterimageBundle(bundle).routeAnchor(learner) != bytes32(0)`. `AfterimageTransit.sol:L45`
- `routeAnchor()` returns non-zero iff all 5 sub-anchors pass (detailed in S-01 path above).
- S-01 traces a complete, unblocked path through all 11 module entry points that satisfies all 5 sub-anchor conditions.

**`isSolved() = true` is reachable via S-01. No unintended shortcuts or bypass paths were found.**
