# Threat Model & Scenarios — CinderFoundry

## 6-Axis Classification

### Actor

- **Actor:** Attacker EOA (learner)
  - Privilege: `tx.origin` must equal the registered learner address; no other privilege
  - Evidence: `CinderRoute.sol:16-18` — `learnerOriginOnly` modifier checks `tx.origin == learner`; `BaseChallenge.sol:22` — `registerLearner()` uses `tx.origin`

- **Actor:** Operator Contract (attacker-deployed intermediary)
  - Privilege: becomes the permanent `operator` of all three modules on its first call to any module; must be a contract (code.length > 0)
  - Evidence: `CinderRoute.sol:21-28` — `_bindOperator()` sets `operator = msg.sender` on first invocation, then enforces consistency

- **Actor:** CinderFactory / CinderForgeHelper
  - Privilege: deploys module contracts; only callable by CinderFoundry's `_init()`
  - Evidence: `CinderFoundry.sol:35-41` — `factory.deploy(learner, seed)` called exclusively from `_init`

- **Actor:** Any EOA (public)
  - Privilege: none by default; can call `Challenge.register()` to become the `challenger`
  - Evidence: `Challenge.sol:9-15` — `register()` is external, no access control beyond `challenger == address(0)`

---

### Entity

- **Entity:** `Challenge` (inherits `CinderFoundry`)
  - Role: entry point for registration and solve verification
  - Boundary: public `register()` and `isSolved()`; `solve()` inherited from BaseChallenge
  - Evidence: `Challenge.sol:6-20`

- **Entity:** `BaseChallenge`
  - Role: manages `registeredByLearner`, `initialized`, `solvedByLearner`, `seedByLearner` state
  - Boundary: `registerLearner()`, `initializeLearner()`, `solve()` are all external; use `tx.origin` for identity
  - Evidence: `BaseChallenge.sol:10-71`

- **Entity:** `CinderFoundry`
  - Role: owns `CinderFactory` (immutable); maps learner addresses to their four deployed contracts
  - Boundary: `_init()` and `_verify()` are internal; `targetAddress()` is external view
  - Evidence: `CinderFoundry.sol:8-55`

- **Entity:** `CinderBundle`
  - Role: read-only aggregator; the sole judge in `_verify()`
  - Boundary: `routeAnchor(address)` and `components()` are public view; no state mutation possible
  - Evidence: `CinderBundle.sol:6-201`

- **Entity:** `CinderEnvelope`
  - Role: deploys the artifact contract; tracks surveyNote, stateAnchor, echoes, settled flag
  - Boundary: all mutating functions gated by `learnerOriginOnly`; operator locked on first call
  - Evidence: `CinderEnvelope.sol:7-193`

- **Entity:** `CinderProgram`
  - Role: deploys the runtime contract with opcode whitelist; tracks probes and settled flag
  - Boundary: all mutating functions gated by `learnerOriginOnly`; opcode scanner enforced in `deployRuntime`
  - Evidence: `CinderProgram.sol:7-232`

- **Entity:** `CinderReservation`
  - Role: deploys a runtime contract via CREATE2 with address prediction; tracks probes and settled flag
  - Boundary: all mutating functions gated by `learnerOriginOnly`; salt reuse prevented by `usedSalt` mapping
  - Evidence: `CinderReservation.sol:7-217`

- **Entity:** Artifact Contract (deployed by attacker via `CinderEnvelope.deployArtifact`)
  - Role: probe responder for Envelope probes; max 1024 bytes; no opcode restriction
  - Boundary: called via `staticcall(abi.encode(probeWord))`
  - Evidence: `CinderEnvelope.sol:182-192` — `_probe()` uses staticcall

- **Entity:** Program Runtime Contract (deployed by attacker via `CinderProgram.deployRuntime`)
  - Role: probe responder for Program probes; max 96 bytes; strict opcode whitelist
  - Boundary: called via `staticcall(abi.encode(probeWord))`; opcode-scanned at deploy time
  - Evidence: `CinderProgram.sol:175-205`, `CinderProgram.sol:227-231`

- **Entity:** Reservation Runtime Contract (deployed by attacker via `CinderReservation.deployReserved`)
  - Role: probe responder for Reservation probes; CREATE2; must self-report its own address in hash outputs
  - Boundary: called via `staticcall(abi.encode(probeWord))`; address is pre-predicted
  - Evidence: `CinderReservation.sol:201-216`

---

### Asset

- **Asset:** `solvedByLearner[challenger]` flag — the isSolved condition
  - Impact if captured: `Challenge.isSolved()` returns `true`; CTF flag is retrievable
  - Evidence: `Challenge.sol:17-19` — `isSolved()` reads `solvedByLearner[challenger]`

- **Asset:** `CinderBundle.routeAnchor(learner)` non-zero return
  - Impact if achievable: triggers `solvedByLearner[learner] = true` in `BaseChallenge.solve()`
  - Evidence: `CinderFoundry.sol:43-48` — `_verify()` calls `routeAnchor()`

- **Asset:** Module `settled` flags (Envelope, Program, Reservation)
  - Impact if prematurely set: would allow `routeAnchor` to pass without correct probe responses
  - Evidence: `CinderBundle.sol:86,113,141` — each `_xxxAnchor()` checks `settled`

- **Asset:** `operator` binding in each module
  - Impact if hijacked: attacker could intercept module calls by front-running the first call
  - Evidence: `CinderRoute.sol:23-28` — first msg.sender becomes permanent operator

---

### Flow

- **Flow:** Registration → Initialization
  - `Challenge.register()` → `tx.origin` stored as `challenger` → `this.registerLearner()` (tx.origin) → `this.initializeLearner()` (tx.origin) → `_init(learner, seed)` → `CinderFactory.deploy()` → four module contracts created
  - Asset affected: `registeredByLearner`, `initialized`, all four `XxxByLearner` mappings
  - Evidence: `Challenge.sol:9-15`, `BaseChallenge.sol:21-37`, `CinderFoundry.sol:35-41`

- **Flow:** Solve path
  - `Challenge.solve()` (external, via tx.origin = learner) → `_verify(learner, seed)` → `CinderBundle.routeAnchor(learner)` → six `_xxxAnchor()` sub-checks → `solvedByLearner[learner] = true`
  - Asset affected: `solvedByLearner`
  - Evidence: `BaseChallenge.sol:40-51`, `CinderFoundry.sol:43-48`, `CinderBundle.sol:23-54`

- **Flow:** Operator contract → Module calls
  - Attacker EOA → Operator Contract → CinderEnvelope/CinderProgram/CinderReservation (all with `tx.origin = learner`)
  - Asset affected: module state (surveyNote, stateAnchor, echoes, settled)
  - Evidence: `CinderRoute.sol:16-28`

- **Flow:** Module → Probe contract (external)
  - `CinderEnvelope._probe()` → `deployedArtifact.staticcall(abi.encode(probeWord))`
  - `CinderProgram._probe()` → `deployedRuntime.staticcall(abi.encode(probeWord))`
  - `CinderReservation._probe()` → `deployedRuntime.staticcall(abi.encode(probeWord))`
  - Asset affected: echo values, anchor values, settled flags
  - Evidence: `CinderEnvelope.sol:188-192`, `CinderProgram.sol:227-231`, `CinderReservation.sol:212-216`

- **Flow:** Ticket / memo derivation chain
  - All tickets and memos are computed as `keccak256(known_values)` using seed, learner, operator, nonces, and prior state anchors — fully deterministic and computable off-chain
  - Evidence: e.g. `CinderEnvelope.sol:66-69` — expectedTicket derivation for `stageCreation`

---

### Status

- **Status:** `challenger == address(0)` — initial state before any registration
  - Risk: anyone can call `register()` to become the challenger (first-come-first-served)
  - Evidence: `Challenge.sol:10` — `require(challenger == address(0))`

- **Status:** `registeredByLearner[learner]` — set by `registerLearner()` via tx.origin
  - Risk: no check for zero address; if tx.origin is zero (impossible in practice), registration could fail
  - Evidence: `BaseChallenge.sol:22-24`

- **Status:** `initialized[learner]` — set by `initializeLearner()` after module deployment
  - Risk: idempotent; second call returns existing seed without re-deploying
  - Evidence: `BaseChallenge.sol:30-37`

- **Status:** `operator == address(0)` — pre-binding state of each module
  - Risk: any contract that calls a module first becomes its operator; window exists between module creation and `bindPeers()` but closes within the same transaction (CinderFactory)
  - Evidence: `CinderRoute.sol:23` — operator set on first call

- **Status:** `surveyNote == bytes32(0)` — pre-survey state per module
  - Risk: survey functions revert if called twice; no re-entry possible
  - Evidence: `CinderEnvelope.sol:49`, `CinderProgram.sol:51`, `CinderReservation.sol:54`

- **Status:** `settled = false` → `settled = true` (per module)
  - Risk: once settled, cannot be unset; no rollback possible
  - Evidence: `CinderEnvelope.sol:177`, `CinderProgram.sol:170`, `CinderReservation.sol:196`

- **Status:** `usedSalt[stagedSalt]` — prevents CREATE2 salt reuse in Reservation
  - Risk: if salt is reused, `SaltAlreadyUsed` reverts; cannot redeploy at the same address
  - Evidence: `CinderReservation.sol:115`, `CinderReservation.sol:38`

---

### Control

- **Control:** `learnerOriginOnly` modifier
  - Mechanism: `tx.origin == learner` check on every state-mutating call
  - Weakness: relies on `tx.origin`; not bypassable by a third-party contract calling on behalf of the learner — actually stronger than `msg.sender` here since it requires the EOA itself to originate the transaction
  - Evidence: `CinderRoute.sol:16-18`

- **Control:** `_bindOperator()` — operator consistency enforcement
  - Mechanism: first contract caller becomes permanent operator; subsequent callers must match
  - Weakness: no explicit authorization check — any contract can become operator if it calls first; however, once bound, operator is immutable
  - Evidence: `CinderRoute.sol:21-28`

- **Control:** Ticket / memo verification in every state transition
  - Mechanism: each function requires a pre-computed `ticket` or `receipt` that incorporates seed, learner, operator, prior stateAnchor, and function-specific constants
  - Weakness: fully deterministic — anyone who knows seed, learner, operator can compute all tickets; no secret randomness
  - Evidence: e.g. `CinderEnvelope.sol:61-73` — `stageCreation` ticket derivation

- **Control:** `sizedOk` check for artifact (Envelope)
  - Mechanism: `0 < deployedArtifact.code.length <= 1024`
  - Weakness: none; attacker controls artifact bytecode so can trivially satisfy this
  - Evidence: `CinderEnvelope.sol:91`, `CinderBundle.sol:81`

- **Control:** Opcode whitelist scanner in `CinderProgram.deployRuntime`
  - Mechanism: scans each byte of runtime code; forbidden opcodes cause `ForbiddenOpcode` revert
  - Weakness: scanner correctly handles PUSH data (skips N bytes after PUSH N); but ADDRESS(0x30), SLOAD(54), CALL(F1) etc. are forbidden — attacker must compute XOR with surveyNote as an embedded constant
  - Evidence: `CinderProgram.sol:175-205`

- **Control:** `create2Matched` flag in Reservation
  - Mechanism: `deployReserved` asserts `deployed != address(0) && deployed == stagedPredicted`
  - Weakness: none — CREATE2 is deterministic; if initHash matches, address matches
  - Evidence: `CinderReservation.sol:123`, `CinderReservation.sol:127`

- **Control:** `PeersAlreadyBound` guard on `bindPeers()`
  - Mechanism: `programModule != address(0) || reservationModule != address(0)` check
  - Weakness: no access control on `bindPeers()` — callable by anyone during the unbound window; however, factory calls it in the same transaction as creation, so the window is zero in practice
  - Evidence: `CinderEnvelope.sol:41-45`, `CinderProgram.sol:43-47`, `CinderReservation.sol:46-50`

- **Control:** `probe` return value validation
  - Mechanism: each `_probe()` call checks the exact 32-byte return value against an expected hash
  - Weakness: attacker controls the probe contracts — expected values are fully computable off-chain using known constants; this is an intentional design requirement, not a weakness
  - Evidence: `CinderEnvelope.sol:128-129`, `CinderProgram.sol:116-118`, `CinderReservation.sol:144-146`

---

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | Challenge | public, no auth | Sets challenger = tx.origin; one-time per contract instance |
| `isSolved()` | Challenge | public view | Reads solvedByLearner[challenger] |
| `registerLearner()` | BaseChallenge | external | Uses tx.origin; idempotent |
| `initializeLearner()` | BaseChallenge | external | Uses tx.origin; idempotent after first call |
| `solve()` | BaseChallenge | external | Uses tx.origin; calls _verify |
| `targetAddress()` | CinderFoundry | external view | Returns address(this) |
| `routeAnchor(address)` | CinderBundle | public view | Primary verification gate; no state mutation |
| `components()` | CinderBundle | external view | Returns three module addresses |
| `bindPeers(prog, res)` | CinderEnvelope | external | No access control; only callable once (PeersAlreadyBound) |
| `surveyArtifact(binder)` | CinderEnvelope | external, learnerOriginOnly | Initializes surveyNote; one-time |
| `stageCreation(hash,memo,ticket)` | CinderEnvelope | external, learnerOriginOnly | Stages artifact hash |
| `deployArtifact(code,receipt)` | CinderEnvelope | external, learnerOriginOnly | Deploys artifact via CREATE |
| `armReview(memo,ticket)` | CinderEnvelope | external, learnerOriginOnly | Arms review anchor |
| `samplePrimary(receipt)` | CinderEnvelope | external, learnerOriginOnly | Probes artifact[primarySigil] |
| `sampleMirror(receipt)` | CinderEnvelope | external, learnerOriginOnly | Probes artifact[secondarySigil] |
| `consolidateEnvelope(receipt)` | CinderEnvelope | external, learnerOriginOnly | Final settle; probes artifact[joinedSigil] |
| `bindPeers(env, res)` | CinderProgram | external | No access control; only callable once |
| `surveyProgram(binder)` | CinderProgram | external, learnerOriginOnly | Initializes surveyNote |
| `stageRuntime(hash,memo,ticket)` | CinderProgram | external, learnerOriginOnly | Stages runtime hash |
| `deployRuntime(code,receipt)` | CinderProgram | external, learnerOriginOnly | Opcode-checked deploy via CREATE |
| `openObservation(memo,ticket)` | CinderProgram | external, learnerOriginOnly | Probes runtime[anchorA] |
| `captureMirror(receipt)` | CinderProgram | external, learnerOriginOnly | Probes runtime[anchorB] |
| `finalizeProgram(receipt)` | CinderProgram | external, learnerOriginOnly | Final settle; probes runtime[anchorA XOR anchorB] |
| `bindPeers(env, prog)` | CinderReservation | external | No access control; only callable once |
| `surveyManifest(binder)` | CinderReservation | external, learnerOriginOnly | Initializes surveyNote |
| `stageReservation(salt,addr,hash,memo,ticket)` | CinderReservation | external, learnerOriginOnly | Predicts CREATE2 address |
| `confirmPrediction(receipt)` | CinderReservation | external, learnerOriginOnly | Verifies address prediction |
| `deployReserved(code,receipt)` | CinderReservation | external, learnerOriginOnly | Deploys via CREATE2 |
| `reviewPrimary(receipt)` | CinderReservation | external, learnerOriginOnly | Probes runtime[primaryProbe] |
| `reviewMirror(receipt)` | CinderReservation | external, learnerOriginOnly | Probes runtime[secondaryProbe] |
| `finalizeReservation(receipt)` | CinderReservation | external, learnerOriginOnly | Final settle; probes runtime[joinedProbe] |

---

## Scenario Candidates

### S-01 — Attacker completes the full construction path (Primary Solve Path)

> Due to all state transitions being deterministic and ticket/memo values being fully computable off-chain,
> the attacker (learner EOA) can orchestrate an operator contract that advances all three modules to `settled = true`
> via the sequential entrypoints, and impact the `solvedByLearner` asset.

- **Pattern:** 01 (Actor → Entity → Asset)
- **EntryPoint:** `Challenge.register()` (initial), then `Challenge.solve()` (final)
- **Intermediate EntryPoints:** `surveyArtifact`, `stageCreation`, `deployArtifact`, `armReview`, `samplePrimary`, `sampleMirror`, `consolidateEnvelope`, and counterpart functions on Program and Reservation — all called via the operator contract
- **Key Observation:** Tickets and memos are `keccak256(seed, learner, operator, nonce, ...)` — fully deterministic and computable by any party that knows the inputs. There is no secret component that prevents the attacker from deriving all required values off-chain.
- **Status:** Unverified — requires implementing operator contract and probe bytecodes

---

### S-02 — Program runtime XOR-responder: no SLOAD needed

> Due to CinderProgram allowing embedded constants (via PUSH32) in the runtime bytecode,
> the attacker can embed `surveyNote_prog` as a 32-byte constant and compute `input XOR surveyNote_prog`
> without any storage reads, satisfying all three probe queries within the 96-byte size limit.

- **Pattern:** 04 (Control / Status conflict — bypassing the restriction by working within it)
- **EntryPoint:** `CinderProgram.deployRuntime(runtimeCode, receipt)`
- **Constraint Interaction:** SLOAD(0x54) is forbidden; ADDRESS(0x30) is forbidden. But surveyNote is known before deployment, so it can be embedded as a PUSH32 constant. The XOR(0x18) opcode is whitelisted (0x01–0x1D range). Size is ~45 bytes, within the 96-byte cap.
- **Evidence:** `CinderProgram.sol:193-204` (whitelist), `CinderProgram.sol:38` (`maxRuntimeSize = 96`)
- **Status:** Unverified — bytecode needs to be authored and tested

---

### S-03 — Reservation runtime self-address via ADDRESS opcode

> Due to CinderReservation placing no opcode restrictions on the deployed runtime,
> the attacker's reservation runtime can call ADDRESS (0x30) at execution time to obtain its own address,
> resolving the circular dependency between pre-predicting the CREATE2 address and embedding that address in the bytecode.

- **Pattern:** 04 (Control / Status conflict — the intended challenge puzzle)
- **EntryPoint:** `CinderReservation.deployReserved(creationCode, receipt)`
- **Mechanism:**
  1. Attacker authors reservation runtime that uses `ADDRESS` opcode to dynamically get its own address
  2. CREATE2 address is pre-predicted using the salt and keccak256(creationCode)
  3. At probe time, the runtime calls `ADDRESS` (returns its own deployed address) and uses it in SHA3 hash computation
  4. The actual deployed address matches the prediction — no circular dependency
- **Evidence:** `CinderReservation.sol:111-130` (deployReserved, no opcode scan), `CinderReservation.sol:201-204` (`_computeCreate2Address`)
- **Status:** Unverified — bytecode needs to be authored

---

### S-04 — Operator binding front-run via `bindPeers()` race

> Due to `bindPeers()` lacking any access control check, an external actor who observes
> module creation in the mempool could theoretically call `bindPeers()` before the factory
> does, registering malicious peer addresses and breaking the coupling invariant.

- **Pattern:** 02 (Actor privilege separation violation)
- **EntryPoint:** `CinderEnvelope.bindPeers(program_, reservation_)` / `CinderProgram.bindPeers(...)` / `CinderReservation.bindPeers(...)`
- **Evidence:** `CinderEnvelope.sol:41-45` — no `msg.sender` check; only `PeersAlreadyBound` guard
- **Practicality:** Extremely low risk. `CinderFactory.deploy()` calls `bindPeers()` in the same transaction as creation (CinderFactory.sol:30-32). No mempool window in a single atomic transaction. On a private/CTF network, MEV front-running is unlikely.
- **Status:** FP (False Positive) for practical exploitation — quarantine if no entrypoint can be demonstrated

---

### S-05 — Operator lock hijack via first-call race

> Due to `_bindOperator()` setting `operator = msg.sender` on the first call with no access control,
> a third-party contract that calls any module function first would permanently lock the attacker out
> of their own modules.

- **Pattern:** 02 (Actor privilege separation violation)
- **EntryPoint:** Any of: `surveyArtifact`, `surveyProgram`, `surveyManifest` (first calls to each module)
- **Evidence:** `CinderRoute.sol:21-28` — `operator` is set on first call with no whitelist
- **Practicality:** The attacker controls when they call these functions. `learnerOriginOnly` ensures `tx.origin == learner`, so the attacker's EOA must sign every transaction. A third party cannot call these functions without the learner's private key. The only risk is if the attacker's operator contract itself is untrusted — but they write it.
- **Status:** FP — `learnerOriginOnly` prevents any third party from being tx.origin

---

### S-06 — `couplingAnchor` distinctness invariant violation (deploy same contract twice)

> Due to `_couplingAnchor()` checking that `envelope.deployedArtifact != program.deployedRuntime != reservation.deployedRuntime`,
> if an attacker accidentally deploys the same bytecode twice and receives the same address (e.g., via CREATE nonce collision),
> the coupling check would fail and `routeAnchor` would return zero.

- **Pattern:** 04 (Control / Status conflict)
- **EntryPoint:** `deployArtifact`, `deployRuntime`, `deployReserved`
- **Evidence:** `CinderBundle.sol:182-184` — three-way distinctness check
- **Practicality:** Each artifact uses a different deployment mechanism (CREATE from Envelope, CREATE from Program, CREATE2 from Reservation) and different bytecodes, so addresses will naturally differ. Not exploitable; it is a constraint the attacker must be aware of.
- **Status:** Informational — not a vulnerability; attacker must ensure three distinct probe contracts

---

## Quarantine

### Q-01 — `surveyNote` manipulation via crafted `binder`

- **Issue:** The `binder` parameter in survey functions is free input that directly influences `surveyNote`. In theory, a carefully chosen `binder` could produce a `surveyNote` that breaks downstream hash checks.
- **Reason for quarantine:** `surveyNote` affects only the deterministic ticket/memo derivation chain. The attacker controls `binder` and can choose any value. All downstream computations simply use whatever `surveyNote` was set — there is no "wrong" surveyNote that would break the system for the attacker. No EntryPoint for attack.
- **Revisit if:** A specific `surveyNote` value (e.g., `bytes32(0)`) could be forced by an adversary to disrupt the protocol — but this would require the adversary to be the learner, who has no incentive to break their own setup.

### Q-02 — Re-initialization via `initializeLearner()` when `initialized[learner] == false`

- **Issue:** `initializeLearner()` can be called by anyone as long as `tx.origin` matches a registered learner address and `initialized[learner]` is false. If a learner is registered but not yet initialized, another party could call `initializeLearner()` to trigger initialization — but `tx.origin` must equal the learner, so this requires the learner's private key.
- **Reason for quarantine:** Requires tx.origin == learner; no third-party exploitation possible.
- **Revisit if:** There is a relay or meta-transaction mechanism on the target network.
