# Threat Model & Scenarios: upside-4-afterimage-transit

## 6-Axis Classification

### Actor

- **Actor**: Attacker (EOA)
  - Privilege: None by default. Becomes `challenger` after calling `Challenge.register()`.
  - Evidence: `Challenge.sol:11` — `challenger = tx.origin`; `Challenge.sol:9` — `require(challenger == address(0))` allows first caller only.

- **Actor**: Attacker Contract (Usher)
  - Privilege: Becomes the locked `usher` on first call to either module. All subsequent calls from the same address only.
  - Evidence: `AfterimageReturndata.sol:231-238` and `AfterimageTransient.sol:176-183` — `_bindOperator()` sets `usher = msg.sender` on first call, then enforces `usher == msg.sender` on all subsequent calls.

- **Actor**: AfterimageFactory (Deployer)
  - Privilege: Deploys and initializes all per-learner contracts; sole caller of `bindLab()` on oracles; sole caller of `initialize()` on Returndata.
  - Evidence: `AfterimageFactory.sol:9` — factory is deployed in `AfterimageTransit` constructor; `AfterimageOracle.sol:15` — `bindLab()` checks `msg.sender == controller` (controller = factory).

- **Actor**: AfterimageReturndata (self-caller)
  - Privilege: Can call `relayBounce()` on itself.
  - Evidence: `AfterimageReturndata.sol:194-195` — `relayBounce()` requires `msg.sender == address(this)`.

---

### Entity

- **Entity**: `Challenge` (AfterimageTransit)
  - Role: CTF shell and lifecycle manager. Holds `solvedByLearner` state.
  - Boundary: `register()` is callable by anyone once (`challenger == address(0)`). `solve()` is callable by anyone but effects only happen for `tx.origin == registered learner`.
  - Evidence: `Challenge.sol:6-20`, `BaseChallenge.sol:40-51`.

- **Entity**: `AfterimageReturndata` (wakeModule)
  - Role: Returndata-cap protocol state machine. Verifies oracle blob size and hash.
  - Boundary: All state-mutating functions gated by `learnerRouteOnly` (tx.origin + contract check). First caller becomes locked usher.
  - Evidence: `AfterimageReturndata.sol:70,85,109,136,152` — all entry functions use `learnerRouteOnly`.

- **Entity**: `AfterimageTransient` (shadeModule)
  - Role: EIP-1153 transient storage verification state machine.
  - Boundary: Same `learnerRouteOnly` gate. First caller becomes locked usher.
  - Evidence: `AfterimageTransient.sol:46,61,82,108,136,156` — all entry functions use `learnerRouteOnly`.

- **Entity**: `AfterimageBundle`
  - Role: Read-only verification aggregator. `routeAnchor()` is the final gate.
  - Boundary: No access control on `routeAnchor()`. Pure view function; only reads state from other modules.
  - Evidence: `AfterimageBundle.sol:21` — `routeAnchor()` is `external view`.

- **Entity**: `AfterimageHarness`
  - Role: TSTORE/TLOAD wrapper owned by the shadeModule. Tests transient storage semantics.
  - Boundary: `draftOpen()` gated to `_observer` (AfterimageTransient). `openDraft()` / `clearDraft()` / `openThenAbort()` / `openThenSettle()` have NO access control.
  - Evidence: `AfterimageHarness.sol:38` — `require(msg.sender == _observer, "ERR")` only on `draftOpen()`.

- **Entity**: `AfterimageOracleBounded`
  - Role: Returns deterministic blob for bounded (small) word counts.
  - Boundary: `blobWords()` gated by `boundLab[msg.sender]`. Only bound labs (Returndata module) can call.
  - Evidence: `AfterimageOracle.sol:21` — `if (!boundLab[msg.sender]) revert BadCaller()`.

- **Entity**: `AfterimageOracleOversize`
  - Role: Returns deterministic blob for oversized (128-word) word counts; also computes fingerprint.
  - Boundary: Same `boundLab` gate. `bindLab()` restricted to `controller` (factory).
  - Evidence: `AfterimageOracle.sol:47-49`, `AfterimageOracle.sol:57-59`.

---

### Asset

- **Asset**: `solvedByLearner[challenger]` flag
  - Impact if set: `Challenge.isSolved()` returns `true`; attacker wins the CTF.
  - Evidence: `Challenge.sol:17-19`, `BaseChallenge.sol:45-47`.

- **Asset**: `usher` slot in both modules
  - Impact if hijacked: Attacker could permanently block the legitimate learner from completing the protocol. Conversely, if attacker controls the usher, they can progress the state machine.
  - Evidence: `AfterimageReturndata.sol:232`, `AfterimageTransient.sol:178` — `usher` is write-once and locks all future calls.

- **Asset**: Module state completeness (all flags + nonce)
  - Impact if reachable: Enables `routeAnchor()` to return non-zero, unlocking solve.
  - Evidence: `AfterimageBundle.sol:83-104` — `_transientAnchor()` checks: `nonce >= 6`, `sawVelvet`, `heardEcho`, `lanternPinned`, `lanternSnuffed`, `successMask == 0x0F`, `nightMark != 0`.

- **Asset**: Oracle blob data integrity
  - Impact if manipulated: `copiedReturndataHash` would not match `spoolHash`; solve would revert.
  - Evidence: `AfterimageReturndata.sol:170-173`, `AfterimageBundle.sol:64-66`.

---

### Flow

- **Flow**: `Challenge.register()` → `registerLearner()` → `initializeLearner()` → `_init()` → `AfterimageFactory.deploy()`
  - Creates all per-learner modules and stores addresses in `returndataByLearner`, `transientByLearner`, `bundleByLearner`.
  - Asset affected: Contract deployment, learner seed generation.
  - Evidence: `Challenge.sol:9-15`, `AfterimageTransit.sol:34-39`, `AfterimageFactory.sol:18-36`.

- **Flow**: Usher contract → `AfterimageTransient.tieRibbon()` → binds usher, sets `ribbonRoute` + `ribbonKnot`
  - First call locks usher. All subsequent transient calls must originate from same usher.
  - Asset affected: `usher` slot (write-once).
  - Evidence: `AfterimageTransient.sol:46-59`, `AfterimageTransient.sol:176-183`.

- **Flow**: Usher contract → `AfterimageReturndata.liftVeil()` → binds same usher, sets `veilGlyph`
  - Must use same contract address as step above for bundle's `_participantAnchor` to pass.
  - Asset affected: `usher` slot in Returndata, `veilGlyph`.
  - Evidence: `AfterimageReturndata.sol:70-83`, `AfterimageBundle.sol:50-55`.

- **Flow**: `AfterimageReturndata.tasteWake()` → `address(this).call(relayBounce)` → `oversizeOracle.blobWords(128, seed)` → returndatasize > cap → assembly revert → `sawCapRevert = true`
  - Internal self-call for oversize probe. Oracle returns 4096 bytes > cap (1024). Assembly revert sets `sawCapRevert`.
  - Asset affected: `sawCapRevert`, `surveyCommit`, `observedOversizeFingerprint`.
  - Evidence: `AfterimageReturndata.sol:98-106`, `AfterimageReturndata.sol:194-212`.

- **Flow**: `AfterimageReturndata.sipSpool()` → `_boundedCopy(captureWindow)` → `boundedOracle.blobWords(words, seed)` → returndatacopy within cap
  - Bounded oracle returns small blob (2–8 words); hash stored as `copiedReturndataHash`.
  - Asset affected: `copiedReturndataHash`, `copiedReturndataSize`.
  - Evidence: `AfterimageReturndata.sol:136-150`, `AfterimageReturndata.sol:214-228`.

- **Flow**: `AfterimageTransient.pressGlass()` → `harness.openDraft()` → `harness.draftOpen()` → `harness.clearDraft()` → verify sticky
  - Tests that TSTORE within transaction is readable (EIP-1153 sticky property).
  - Asset affected: `sawVelvet = true`, `successMask |= 0x01`.
  - Evidence: `AfterimageTransient.sol:61-80`.

- **Flow**: `AfterimageTransient.echoGlass()` → `harness.call(openThenAbort)` → revert → `harness.draftOpen()` → verify rollback
  - Tests that TSTORE in a reverted call is rolled back (EIP-1153 rollback property).
  - Asset affected: `heardEcho = true`, `successMask |= 0x02`.
  - Evidence: `AfterimageTransient.sol:82-106`.

- **Flow**: `AfterimageBundle.routeAnchor()` → 5 sub-anchors → keccak256 aggregate hash
  - Read-only. Reads state from both modules and computes final proof hash.
  - Asset affected: None (view only); determines `isSolved()` return value.
  - Evidence: `AfterimageBundle.sol:21-38`.

- **Flow**: `BaseChallenge.solve()` → `_verify()` → `routeAnchor()` → `solvedByLearner[learner] = true`
  - Final step. Called via `tx.origin == learner` (EOA directly or via contract).
  - Asset affected: `solvedByLearner` flag.
  - Evidence: `BaseChallenge.sol:40-51`.

---

### Status

- **Status**: `challenger == address(0)` (pre-registration)
  - Risk: `Challenge.register()` can be called by any EOA exactly once; no caller whitelist.
  - Evidence: `Challenge.sol:10`.

- **Status**: `initialized[learner] == false` (pre-initialization)
  - Risk: `initializeLearner()` is idempotent — calling again when already initialized just returns existing seed; no re-init risk.
  - Evidence: `BaseChallenge.sol:30-37`.

- **Status**: `usher == address(0)` in each module (pre-bind)
  - Risk: First contract caller to any gated function permanently locks the usher. If attacker's contract is the first caller on both, they control both modules' usher.
  - Evidence: `AfterimageReturndata.sol:231-238`, `AfterimageTransient.sol:176-183`.

- **Status**: `shadeModule == address(0)` / `wakeModule == address(0)` (pre-link)
  - Risk: `linkShade()` and `linkWake()` have no caller access control; only protected by zero-address check (write-once). Both are called immediately during factory deploy, so exploiting this window would require a race in the same transaction.
  - Evidence: `AfterimageReturndata.sol:65-68`, `AfterimageTransient.sol:41-44`.

- **Status**: `sawCapRevert`, `sawVelvet`, `heardEcho`, `lanternPinned`, `lanternSnuffed` (sequential lifecycle flags)
  - Risk: Functions check these flags to enforce ordering. Out-of-order calls revert with `InvalidPayload`.
  - Evidence: `AfterimageReturndata.sol:111-114`, `AfterimageTransient.sol:110-111`.

- **Status**: `routeInitialized == false` (AfterimageReturndata pre-initialize)
  - Risk: `initialize()` is external with no caller check; `_initializeRoute()` prevents double-init. Since factory calls `initialize()` immediately after deployment, the window is within the deploy transaction only.
  - Evidence: `AfterimageReturndata.sol:46-63`, `AfterimageRoute.sol:16-19`.

- **Status**: EIP-1153 transient storage per-transaction reset
  - Harness `openDraft()` / `clearDraft()` have no access control, but transient storage resets between transactions. Intra-transaction interference from external calls is impossible during sequential Solidity execution.
  - Evidence: `AfterimageHarness.sol:12-16`, `AfterimageHarness.sol:32-35`.

---

### Control

- **Control**: `learnerRouteOnly` modifier
  - Rule: `tx.origin == learner`, `msg.sender != tx.origin`, `msg.sender.code.length > 0`
  - Weakness: Requires attacker to deploy a dedicated helper contract. No weakness beyond the intended design.
  - Evidence: `AfterimageRoute.sol:22-26`.

- **Control**: `_bindOperator()` usher lock
  - Rule: Write-once `usher = msg.sender`; subsequent callers must match.
  - Weakness: No explicit restriction on which contract can be the first caller (beyond `learnerRouteOnly`). Since `learnerRouteOnly` requires `tx.origin == learner`, only the legitimate learner's contracts can bind the usher.
  - Evidence: `AfterimageReturndata.sol:231-238`.

- **Control**: Ticket/Memo/Receipt validation chain
  - Rule: Every function requires a correctly computed cryptographic commitment derived from prior state hashes, seed, learner, and usher.
  - Weakness: All values are deterministic and computable off-chain once seed and usher address are known. No on-chain entropy is introduced after initialization.
  - Evidence: e.g., `AfterimageReturndata.sol:74-80` (`liftVeil`), `AfterimageTransient.sol:50-58` (`tieRibbon`).

- **Control**: Oracle `boundLab` access control
  - Rule: `blobWords()` and `fingerprint()` require `boundLab[msg.sender] == true`. Only factory can call `bindLab()`.
  - Weakness: None. Factory is the sole controller; lab binding is write-append only within the deploy transaction.
  - Evidence: `AfterimageOracle.sol:15-17`, `AfterimageOracle.sol:21-23`.

- **Control**: `relayBounce()` self-call only
  - Rule: `msg.sender == address(this)` check prevents external calls.
  - Weakness: None. The function can only be triggered via internal self-call in `tasteWake()`.
  - Evidence: `AfterimageReturndata.sol:194-196`.

- **Control**: `draftOpen()` observer-only read
  - Rule: `require(msg.sender == _observer)` — only AfterimageTransient can read harness TSTORE.
  - Weakness: Other harness functions (`openDraft`, `clearDraft`, `openThenAbort`, `openThenSettle`) lack access control. However, since transient storage is per-contract and resets per-transaction, external calls cannot interfere with an in-progress transaction.
  - Evidence: `AfterimageHarness.sol:38-39`.

- **Control**: `copiedReturndataHash == spoolHash` equality check in `lacquerSpool()`
  - Rule: Enforces that the bounded oracle returns exactly the same data as computed during initialization.
  - Weakness: Both use identical `_buildBlob(words, seed)` logic. The oracle and initialization computation are equivalent; hash equality is deterministically achievable.
  - Evidence: `AfterimageReturndata.sol:170-173`.

---

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | Challenge | Anyone (once) | Sets `challenger = tx.origin`; bootstraps all modules |
| `solve()` | Challenge/BaseChallenge | Anyone (tx.origin = learner) | Triggers `_verify()` → `routeAnchor()` |
| `registerLearner()` | BaseChallenge | Anyone (tx.origin) | Sets `registeredByLearner[tx.origin]` |
| `initializeLearner()` | BaseChallenge | Registered learner | Deploys modules; idempotent |
| `isSolved(address)` | BaseChallenge | View, anyone | Reads `solvedByLearner` |
| `initialize(...)` | AfterimageReturndata | External, no auth (write-once via `_initializeRoute`) | Called by factory immediately; window closed in deploy tx |
| `linkShade(address)` | AfterimageReturndata | External, no auth (write-once) | Called by factory; window closed in deploy tx |
| `liftVeil(memo, ticket)` | AfterimageReturndata | `learnerRouteOnly` | Step 1 of returndata machine; binds usher |
| `tasteWake(words, receipt)` | AfterimageReturndata | `learnerRouteOnly` | Step 2; oversized oracle probe; self-call to `relayBounce` |
| `windSpool(words, memo, ticket)` | AfterimageReturndata | `learnerRouteOnly` | Step 3; arms capture |
| `sipSpool(receipt)` | AfterimageReturndata | `learnerRouteOnly` | Step 4; executes bounded copy |
| `lacquerSpool(receipt)` | AfterimageReturndata | `learnerRouteOnly` | Step 5; finalizes; verifies hash equality |
| `relayBounce(source, words)` | AfterimageReturndata | `address(this)` only | Internal; invokes oversize oracle; cap-revert mechanism |
| `linkWake(address)` | AfterimageTransient | External, no auth (write-once) | Called by factory; window closed in deploy tx |
| `tieRibbon(binder, ticket)` | AfterimageTransient | `learnerRouteOnly` | Step 1 of transient machine; binds usher |
| `pressGlass(receipt)` | AfterimageTransient | `learnerRouteOnly` | Step 2; TSTORE sticky test |
| `echoGlass(memo, ticket)` | AfterimageTransient | `learnerRouteOnly` | Step 3; TSTORE rollback test |
| `pinLantern(memo, ticket)` | AfterimageTransient | `learnerRouteOnly` | Step 4; TSTORE cleanup test |
| `snuffLantern(receipt)` | AfterimageTransient | `learnerRouteOnly` | Step 5; TSTORE settle test |
| `nameNight(receipt)` | AfterimageTransient | `learnerRouteOnly` | Step 6; final seal |
| `routeAnchor(address)` | AfterimageBundle | View, anyone | Reads both modules; final verification gate |
| `components()` | AfterimageBundle | View, anyone | Returns (wakeModule, shadeModule) |
| `openDraft()` | AfterimageHarness | Anyone (no auth) | Sets TSTORE(0,1) in harness context |
| `clearDraft()` | AfterimageHarness | Anyone (no auth) | Sets TSTORE(0,0) in harness context |
| `openThenAbort()` | AfterimageHarness | Anyone (no auth) | Sets TSTORE(0,1) then reverts |
| `openThenSettle()` | AfterimageHarness | Anyone (no auth) | Sets TSTORE(0,1) then TSTORE(0,0) |
| `draftOpen()` | AfterimageHarness | Observer only | Reads TSTORE(0); only AfterimageTransient can call |
| `blobWords(words, salt)` | OracleBounded/Oversize | `boundLab` only | Returns deterministic blob |
| `fingerprint(words, salt)` | OracleOversize | `boundLab` only | Returns keccak256 fingerprint |
| `bindLab(address)` | OracleBounded/Oversize | `controller` only | Grants lab access; controller = factory |

---

## Scenario Candidates

### S-01 — Protocol Navigation: Actor completes the full multi-step state machine

**Pattern 01 — Actor → Entity → Asset**

> Due to the protocol's fully deterministic hash chain (all memo/ticket/receipt values derivable from public seed + usher address), the attacker's usher contract can call all 11 module entry points in the correct interleaved order via `Challenge.solve()` and trigger `solvedByLearner[challenger] = true`.

- EntryPoint: `Challenge.register()` (registration), then all `learnerRouteOnly` module functions, then `Challenge.solve()`
- Pattern: 01
- Status: **Primary solve path — all values computable off-chain**

---

### S-02 — Usher Slot Hijack: Unauthorized actor locks module usher before legitimate user

**Pattern 02 — Actor Privilege Separation Violation**

> Due to `_bindOperator()` locking the usher to the first caller, a racing contract (with the same EOA tx.origin as the learner) could lock the usher to an address other than the attacker's intended solve contract, permanently blocking the protocol.

- EntryPoint: `AfterimageReturndata.liftVeil()` or `AfterimageTransient.tieRibbon()`
- Pattern: 02
- Status: **Not externally exploitable** — `learnerRouteOnly` ensures `tx.origin == learner` for the usher to be set. The learner EOA controls the tx. No third party can trigger this.
- Threat to: Only a self-inflicted mistake (calling wrong contract first) would trigger this.

---

### S-03 — Forced State via Harness: Attacker manipulates harness TSTORE between transient state machine calls

**Pattern 05 — Trust Boundary Crossing**

> Due to `openDraft()` and `clearDraft()` on AfterimageHarness having no caller access control, an attacker could potentially call `harness.clearDraft()` between `pressGlass()` TSTORE operations to interfere with the sticky test.

- EntryPoint: `AfterimageHarness.clearDraft()` (no access control)
- Pattern: 05
- Status: **Not exploitable** — EIP-1153 transient storage resets at the start of every new transaction. Within a single transaction, execution is sequential and cannot be interrupted by an external actor. An attacker in a separate tx cannot interfere with the in-progress tx.
- Verdict: FP

---

### S-04 — Oracle Blob Manipulation: Attacker substitutes oracle return data to fake hash match

**Pattern 03 — Forced Control Between Entities**

> Due to Returndata trusting the oracle's `blobWords()` return via `returndatacopy`, if an attacker could inject a manipulated oracle response, they could force `copiedReturndataHash` to match a desired `spoolHash`.

- EntryPoint: `AfterimageOracleBounded.blobWords()` or `AfterimageOracleOversize.blobWords()`
- Pattern: 03
- Status: **Not exploitable** — `boundLab[msg.sender]` gate prevents unauthorized callers. `bindLab()` is controller-only (factory is controller). The oracles are bound to the specific Returndata lab address during factory deploy. No path for external manipulation.
- Verdict: FP

---

### S-05 — Re-initialization: Attacker calls `initialize()` on a fresh Returndata before factory does

**Pattern 04 — Control / Status Conflict**

> Due to `AfterimageReturndata.initialize()` having no caller access control (only re-init protection via `routeInitialized` flag), if an attacker could call `initialize()` before the factory does, they could set a malicious learner address.

- EntryPoint: `AfterimageReturndata.initialize(learner, seed, boundedOracle, oversizeOracle)`
- Pattern: 04
- Status: **Not exploitable** — `initialize()` is called atomically within `AfterimageFactory.deploy()`. The Returndata contract is freshly deployed and immediately initialized in the same transaction. No external caller can front-run within the same deployment transaction.
- Verdict: FP

---

### S-06 — linkShade/linkWake Front-run: Attacker binds wrong transient module before factory does

**Pattern 04 — Control / Status Conflict**

> Due to `linkShade()` and `linkWake()` having no caller access control (only zero-address write-once protection), if an attacker called `linkShade()` on a freshly deployed Returndata before the factory's `returndataTarget.linkShade(address(transientTarget))`, they could bind a malicious transient module.

- EntryPoint: `AfterimageReturndata.linkShade(address)`, `AfterimageTransient.linkWake(address)`
- Pattern: 04
- Status: **Not exploitable** — Same atomic deployment argument as S-05. Both `linkShade` and `linkWake` are called in the same transaction as `deploy()`. No external actor can interpose.
- Verdict: FP

---

### S-07 — Same-Usher Bypass: Attacker uses two separate contracts as usher for the two modules

**Pattern 02 — Actor Privilege Separation Violation**

> Due to `_participantAnchor()` in AfterimageBundle requiring `returndata_.usher() == transient_.usher()`, if an attacker used different contracts for the first call to each module, `_participantAnchor()` would return `bytes32(0)`, blocking solve.

- EntryPoint: `AfterimageReturndata.liftVeil()`, `AfterimageTransient.tieRibbon()`
- Pattern: 02
- Status: **Design constraint, not a vulnerability** — The attacker must use a single contract to be the first caller on both modules. This is a protocol requirement the attacker must satisfy to solve the challenge.
- Implication: The solve contract must call both `tieRibbon` (transient) and `liftVeil` (returndata) before any other contract does, establishing the same `usher` address in both.

---

## Quarantine

### Q-01 — Oracle Fingerprint Forgery

**Issue**: The `wakeFingerprint` is `keccak256("AFTER_OVERSIZE_FP", oversizeWords, seed_)`. The `oversizeOracle.fingerprint()` returns `keccak256("AFTER_OVERSIZE_FP", words, salt)`. If both use identical inputs, they match. An attacker might try to call fingerprint with different (words, seed) to produce a matching hash.

**Reason for Quarantine**: `fingerprint()` is gated by `boundLab[msg.sender]`. Only the bound Returndata lab can call it. No external EntryPoint exists for an attacker to invoke `fingerprint()` directly.

**Revisit if**: A way to bypass `boundLab` gate is discovered, or a hash collision with the `wakeFingerprint` computation is found.

---

### Q-02 — `solve()` Called Without Full State Completion

**Issue**: `BaseChallenge.solve()` is callable by anyone with `tx.origin == learner`. If an attacker finds a way to make `routeAnchor()` return non-zero without completing all protocol steps, they could short-circuit.

**Reason for Quarantine**: All 5 sub-anchors in `routeAnchor()` have multiple independent flag checks. No single step can satisfy all checks simultaneously without executing the full protocol. Hash pre-image resistance prevents forgery.

**Revisit if**: A logic error is found in any anchor sub-function that returns non-zero on a zero-state.

---

## Cross-Module Dependency Graph

```
tieRibbon (T)
    │
    ├──► sets T.ribbonKnot, T.usher, T.ribbonRoute
    │
liftVeil (R)
    │
    ├──► sets R.veilGlyph, R.usher, R.ribbonRoute
    │         ▲
pressGlass (T)──(reads R.veilGlyph)
    │
    ├──► sets T.sawVelvet, T.glassMark, T.successMask|=0x01
    │
tasteWake (R)
    │
    ├──► sets R.sawCapRevert, R.surveyCommit, R.oversizeProbeCount
    │         ▲
echoGlass (T)──(reads R.surveyCommit)
    │
    ├──► sets T.heardEcho, T.echoMark, T.successMask|=0x02
    │
pinLantern (T)
    │
    ├──► sets T.lanternPinned, T.lanternMark, T.successMask|=0x04
    │         ▲
windSpool (R)──(reads T.sawVelvet, T.ribbonKnot, T.successMask)
    │
    ├──► sets R.spoolGlyph, R.stagedCaptureWords
    │
sipSpool (R)
    │
    ├──► sets R.stagedCopyHash, updates R.spoolGlyph
    │         ▲
snuffLantern (T)──(reads R.spoolGlyph)
    │
    ├──► sets T.lanternSnuffed, T.successMask|=0x08
    │         ▲
lacquerSpool (R)──(reads T.lanternPinned, T.lanternMark)
    │
    ├──► sets R.copiedReturndataHash, R.lacquerMark
    │         ▲
nameNight (T)──(reads R.copiedReturndataHash, R.lacquerMark)
    │
    ├──► sets T.nightMark; T.nonce=6; T.successMask=0x0F
    │
solve() → routeAnchor() → isSolved() = true
```
