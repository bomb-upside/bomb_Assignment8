# Static Findings — CinderFoundry

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | `_generate()` | BaseChallenge | Seed fully deterministic (chainid + contract + learner + name); no randomness | BaseChallenge.sol:66 | S-01 | Confirmed |
| 2 | `stageCreation / stageRuntime / stageReservation` | All modules | All ticket/memo values are keccak256 of fully public inputs; no secret component prevents off-chain derivation | CinderEnvelope.sol:61-69, CinderProgram.sol:63-70, CinderReservation.sol:74-87 | S-01 | Confirmed |
| 3 | `deployRuntime` | CinderProgram | PUSH32(0x7F) whitelisted → surveyNote embeddable as 32-byte constant; XOR(0x18) whitelisted → 45-byte XOR responder fits within 96-byte cap | CinderProgram.sol:179, 193-204 | S-02 | Confirmed |
| 4 | `deployReserved` | CinderReservation | No opcode scanner → ADDRESS(0x30) usable at runtime; CREATE2 address fully predictable before deployment | CinderReservation.sol:111-130, 201-204 | S-03 | Confirmed |
| 5 | `bindPeers()` | CinderEnvelope / CinderProgram / CinderReservation | No access control; any caller can set peer addresses | CinderEnvelope.sol:41-45, CinderProgram.sol:43-47, CinderReservation.sol:46-50 | S-04 | FP — factory calls bindPeers atomically in same tx as creation (CinderFactory.sol:30-32); zero mempool window |
| 6 | `_bindOperator()` | CinderRoute | First msg.sender with code.length > 0 becomes permanent operator; no allowlist | CinderRoute.sol:21-28 | S-05 | FP — learnerOriginOnly on every caller enforces tx.origin == learner; no third party can be tx.origin |
| 7 | `_couplingAnchor()` | CinderBundle | Three deployed contracts must be pairwise-distinct addresses | CinderBundle.sol:182-184 | S-06 | Informational — three separate deployer contracts (different CREATE/CREATE2 deployers) guarantee natural distinctness |

---

## Entry Point List

| Function | Contract | Visibility | Modifiers | External Calls | Access Control |
|----------|----------|------------|-----------|----------------|----------------|
| `register()` | Challenge | external | none | `this.registerLearner()`, `this.initializeLearner()` | `challenger == address(0)` only |
| `isSolved()` | Challenge | external view | none | none | none |
| `registerLearner()` | BaseChallenge | external | none | none | none |
| `initializeLearner()` | BaseChallenge | external | none | `_init()` → `factory.deploy()` | requires `registeredByLearner[tx.origin]` |
| `solve()` | BaseChallenge | external | none | `_verify()` → `CinderBundle.routeAnchor()` | requires registered + initialized |
| `targetAddress()` | CinderFoundry | external view | none | none | none |
| `routeAnchor(address)` | CinderBundle | external view | none | 6 cross-module staticreads | none |
| `components()` | CinderBundle | external view | none | none | none |
| `bindPeers(prog, res)` | CinderEnvelope | external | **none** | none | PeersAlreadyBound guard only |
| `surveyArtifact(binder)` | CinderEnvelope | external | `learnerOriginOnly` | `_bindOperator()` | tx.origin == learner |
| `stageCreation(hash,memo,ticket)` | CinderEnvelope | external | `learnerOriginOnly` | `programModule.surveyNote()` | tx.origin == learner |
| `deployArtifact(code,receipt)` | CinderEnvelope | external | `learnerOriginOnly` | `_create()` (CREATE opcode) | tx.origin == learner |
| `armReview(memo,ticket)` | CinderEnvelope | external | `learnerOriginOnly` | `reservationModule.predictionAnchor()` | tx.origin == learner |
| `samplePrimary(receipt)` | CinderEnvelope | external | `learnerOriginOnly` | `_probe()` → staticcall on artifact | tx.origin == learner |
| `sampleMirror(receipt)` | CinderEnvelope | external | `learnerOriginOnly` | `_probe()` → staticcall on artifact | tx.origin == learner |
| `consolidateEnvelope(receipt)` | CinderEnvelope | external | `learnerOriginOnly` | `programModule.observeAnchor()`, `reservationModule.reviewAnchor()`, `_probe()` | tx.origin == learner |
| `bindPeers(env, res)` | CinderProgram | external | **none** | none | PeersAlreadyBound guard only |
| `surveyProgram(binder)` | CinderProgram | external | `learnerOriginOnly` | `_bindOperator()` | tx.origin == learner |
| `stageRuntime(hash,memo,ticket)` | CinderProgram | external | `learnerOriginOnly` | `reservationModule.surveyNote()` | tx.origin == learner |
| `deployRuntime(code,receipt)` | CinderProgram | external | `learnerOriginOnly` | `_scanRuntimeShape()`, `_create()` | tx.origin == learner; opcode whitelist enforced |
| `openObservation(memo,ticket)` | CinderProgram | external | `learnerOriginOnly` | `envelopeModule.deployedArtifact()`, `_probe()` | tx.origin == learner |
| `captureMirror(receipt)` | CinderProgram | external | `learnerOriginOnly` | `_probe()` | tx.origin == learner |
| `finalizeProgram(receipt)` | CinderProgram | external | `learnerOriginOnly` | `envelopeModule.reviewAnchor()`, `reservationModule.predictionAnchor()`, `_probe()` | tx.origin == learner |
| `bindPeers(env, prog)` | CinderReservation | external | **none** | none | PeersAlreadyBound guard only |
| `surveyManifest(binder)` | CinderReservation | external | `learnerOriginOnly` | `_bindOperator()` | tx.origin == learner |
| `stageReservation(salt,addr,hash,memo,ticket)` | CinderReservation | external | `learnerOriginOnly` | `envelopeModule.surveyNote()` | tx.origin == learner |
| `confirmPrediction(receipt)` | CinderReservation | external | `learnerOriginOnly` | `_computeCreate2Address()` | tx.origin == learner |
| `deployReserved(code,receipt)` | CinderReservation | external | `learnerOriginOnly` | `_create2()` (CREATE2 opcode) | tx.origin == learner; **no opcode scan** |
| `reviewPrimary(receipt)` | CinderReservation | external | `learnerOriginOnly` | `programModule.deployedRuntime()`, `_probe()` | tx.origin == learner |
| `reviewMirror(receipt)` | CinderReservation | external | `learnerOriginOnly` | `_probe()` | tx.origin == learner |
| `finalizeReservation(receipt)` | CinderReservation | external | `learnerOriginOnly` | `envelopeModule.reviewAnchor()`, `programModule.observeAnchor()`, `_probe()` | tx.origin == learner |

---

## End-to-End Path Traces

### S-01: Full Construction Path (Primary Solve Path)

All ticket/memo values are `keccak256` of fully public inputs (seed, learner, operator, module addresses, prior stateAnchor, string constants). No secret prevents off-chain derivation.

```
[Phase 0 — Registration]
1. Attacker EOA calls Challenge.register()                               [Challenge.sol:9]
   → require(challenger == address(0))                                   [Challenge.sol:10]
   → challenger = tx.origin  (learner)                                   [Challenge.sol:11]
   → this.registerLearner()
       registeredByLearner[learner] = true                               [BaseChallenge.sol:22]
   → this.initializeLearner()
       seed = keccak256(chainid, challenge_addr, learner, "CinderFoundry") [BaseChallenge.sol:66]
       ← fully deterministic; no randomness
       → _init(learner, seed)
           → factory.deploy(learner, seed)                               [CinderFoundry.sol:36]
               new CinderEnvelope(learner, seed)
               new CinderProgram(learner, seed)
               new CinderReservation(learner, seed)
               envelopeTarget.bindPeers(program, reservation)            [CinderFactory.sol:30]
               programTarget.bindPeers(envelope, reservation)            [CinderFactory.sol:31]
               reservationTarget.bindPeers(envelope, program)            [CinderFactory.sol:32]
               new CinderBundle(learner, envelope, program, reservation)
   Assets set: registeredByLearner, initialized, seedByLearner,
               envelopeByLearner, programByLearner, reservationByLearner, bundleByLearner

[Phase 1 — Operator Contract Deployment]
2. Attacker deploys OperatorContract  (code.length > 0 required)        [CinderRoute.sol:22]
   operator address known; not yet bound on any module.

[Phase 2 — Surveys  (all three before any staging)]
3. OperatorContract calls CinderEnvelope.surveyArtifact(binder)          [CinderEnvelope.sol:47]
   learnerOriginOnly: tx.origin == learner ✓                            [CinderRoute.sol:16-18]
   _bindOperator(): operator = OperatorContract (first call)            [CinderRoute.sol:23-25]
   surveyNote_env = keccak256(seed, learner, operator, envelope, binder, "CINDER_ENV_SURVEY")
   stateAnchor_env = keccak256(surveyNote_env, envelope, 0x11)

4. OperatorContract calls CinderProgram.surveyProgram(binder)            [CinderProgram.sol:49]
   _bindOperator(): operator confirmed same (OperatorMismatch guard)    [CinderRoute.sol:27]
   surveyNote_prog = keccak256(seed, learner, operator, program, binder, "CINDER_PROG_SURVEY")
   stateAnchor_prog = keccak256(surveyNote_prog, program, 0x21)

5. OperatorContract calls CinderReservation.surveyManifest(binder)       [CinderReservation.sol:52]
   surveyNote_res = keccak256(seed, learner, operator, reservation, binder, "CINDER_RES_SURVEY")
   stateAnchor_res = keccak256(surveyNote_res, reservation, 0x31)

[Phase 3 — Staging]
6. stageRuntime(hash_prog, memo_prog, ticket_prog)                       [CinderProgram.sol:58]
   prerequisite: reservation.surveyNote() != 0                          [CinderProgram.sol:61]
   memo   = keccak256(surveyNote_prog, surveyNote_res, hash_prog, operator, "CINDER_PROG_STAGE")
   ticket = keccak256(address(program), learner, operator, surveyNote_prog, hash_prog, memo, 1, "CINDER_PROG_STAGE")
   NOTE: ticket uses address(this), NOT seed — asymmetry vs Envelope    [CinderProgram.sol:69 vs CinderEnvelope.sol:67]

7. stageReservation(salt, predicted_addr, hash_res, memo_res, ticket_res) [CinderReservation.sol:61]
   prerequisite: envelope.surveyNote() != 0                             [CinderReservation.sol:72]
   predicted_addr = keccak256(0xff ++ reservation ++ salt ++ hash_res)[12:]  [CinderReservation.sol:201-204]
   memo   = keccak256(surveyNote_res, surveyNote_env, salt, predicted_addr, hash_res, operator, "CINDER_RES_STAGE")
   ticket = keccak256(seed, learner, operator, surveyNote_res, salt, predicted_addr, hash_res, memo, 1, "CINDER_RES_STAGE")

8. stageCreation(hash_env, memo_env, ticket_env)                        [CinderEnvelope.sol:56]
   prerequisite: program.surveyNote() != 0                              [CinderEnvelope.sol:59]
   memo   = keccak256(surveyNote_env, surveyNote_prog, hash_env, operator, "CINDER_ENV_STAGE")
   ticket = keccak256(seed, learner, operator, surveyNote_env, hash_env, memo, 1, "CINDER_ENV_STAGE")

[Phase 4 — Deployment]
9. deployRuntime(runtime_code_45b, receipt_prog)                        [CinderProgram.sol:78]
   size check: 0 < len <= 96                                            [CinderProgram.sol:82]
   receipt = keccak256(stateAnchor_prog, hash_prog, operator, program, "CINDER_PROG_DEPLOY")
   _scanRuntimeShape(runtime_code): opcode whitelist enforced           [CinderProgram.sol:175-205]
   _buildCreationCode(): standard deployer prefix wraps runtime         [CinderProgram.sol:207-219]
   CREATE → deployedRuntime_prog;  runtimeWhitelistOk = true

10. confirmPrediction(receipt_pred)                                     [CinderReservation.sol:96]
    receipt = keccak256(stateAnchor_res, stagedSalt, stagedPredicted, operator, "CINDER_RES_PREDICT")
    _computeCreate2Address(...) == stagedPredicted verified             [CinderReservation.sol:103-104]
    predictionAnchor set

11. deployReserved(creation_code_res, receipt_res)                      [CinderReservation.sol:111]
    NO opcode scan
    receipt = keccak256(predictionAnchor, hash_res, operator, reservation, "CINDER_RES_DEPLOY")
    CREATE2(creationCode, stagedSalt) → deployed == stagedPredicted verified [CinderReservation.sol:123]
    create2Matched = true

12. deployArtifact(artifact_code, receipt_env)                          [CinderEnvelope.sol:76]
    receipt = keccak256(stateAnchor_env, hash_env, operator, envelope, "CINDER_ENV_DEPLOY")
    CREATE → deployedArtifact
    sizedOk = (0 < code.length <= 1024)                                [CinderEnvelope.sol:91]

[Phase 5 — Observation / Review  (cross-module ordering)]
13. openObservation(memo, ticket)                                       [CinderProgram.sol:101]
    prerequisite: envelope.deployedArtifact() != 0                     [CinderProgram.sol:104]
    _probe(anchorA) → expected: anchorA XOR surveyNote_prog             [CinderProgram.sol:117]
    observedMask verified == surveyNote_prog                            [CinderProgram.sol:121]
    observeAnchor set

14. armReview(memo, ticket)                                             [CinderEnvelope.sol:96]
    prerequisite: reservation.predictionAnchor() != 0                  [CinderEnvelope.sol:99]
    reviewAnchor_env set

15. captureMirror(receipt)                                              [CinderProgram.sol:128]
    _probe(anchorB) → expected: anchorB XOR observedMask (= anchorB XOR surveyNote_prog) [CinderProgram.sol:137]
    mirrorEcho_prog set

16. reviewPrimary(receipt)                                              [CinderReservation.sol:132]
    prerequisite: program.deployedRuntime() != 0                       [CinderReservation.sol:135]
    _probe(primaryProbe) → expected: keccak256(primaryProbe, surveyNote_res, deployedRuntime_res, 0x11) [CinderReservation.sol:145]
    reviewAnchor_res set

17. reviewMirror(receipt)                                               [CinderReservation.sol:154]
    _probe(secondaryProbe) → expected: keccak256(secondaryProbe, surveyNote_res, deployedRuntime_res, 0x22) [CinderReservation.sol:163]
    observed != primaryEcho required                                    [CinderReservation.sol:164]
    mirrorEcho_res set

18. samplePrimary(receipt)                                              [CinderEnvelope.sol:119]
    prerequisite: reviewAnchor_env != 0                                [CinderEnvelope.sol:121]
    _probe(primarySigil) → expected: keccak256(primarySigil, surveyNote_env, 0x11)  [CinderEnvelope.sol:128]
    primaryEcho_env set

19. sampleMirror(receipt)                                               [CinderEnvelope.sol:136]
    _probe(secondarySigil) → expected: keccak256(secondarySigil, surveyNote_env, 0x22) [CinderEnvelope.sol:145]
    observed != primaryEcho_env required                               [CinderEnvelope.sol:146]
    mirrorEcho_env set

[Phase 6 — Finalization]
20. finalizeProgram(receipt)                                            [CinderProgram.sol:145]
    prerequisites: envelope.reviewAnchor() != 0                        [CinderProgram.sol:148]
                   reservation.predictionAnchor() != 0                 [CinderProgram.sol:149]
    receipt = keccak256(observeAnchor, reviewAnchor_env, predictionAnchor, operator, program, "CINDER_PROG_FINAL")
    _probe(anchorA XOR anchorB) → expected: (anchorA XOR anchorB) XOR surveyNote_prog [CinderProgram.sol:165]
    result != mirrorEcho_prog required                                  [CinderProgram.sol:166]
    settled_prog = true, programProbeOk = true

21. finalizeReservation(receipt)                                        [CinderReservation.sol:171]
    prerequisites: envelope.reviewAnchor() != 0                        [CinderReservation.sol:174]
                   program.observeAnchor() != 0                        [CinderReservation.sol:175]
    receipt = keccak256(reviewAnchor_res, reviewAnchor_env, observeAnchor, operator, reservation, "CINDER_RES_FINAL")
    _probe(primaryProbe XOR secondaryProbe) → expected: keccak256(joinedProbe, surveyNote_res, deployedRuntime_res, 0x33) [CinderReservation.sol:191]
    result != mirrorEcho_res required                                   [CinderReservation.sol:192]
    settled_res = true, runtimeCheckOk = true

22. consolidateEnvelope(receipt)                                        [CinderEnvelope.sol:153]
    prerequisites: program.observeAnchor() != 0                        [CinderEnvelope.sol:156]
                   reservation.reviewAnchor() != 0                     [CinderEnvelope.sol:157]
    receipt = keccak256(reviewAnchor_env, observeAnchor, reviewAnchor_res, operator, envelope, "CINDER_ENV_JOIN")
    joinedSigil = primarySigil XOR secondarySigil
    _probe(joinedSigil) → expected: keccak256(joinedSigil, surveyNote_env, 0x33) [CinderEnvelope.sol:173]
    result != primaryEcho_env && != mirrorEcho_env required             [CinderEnvelope.sol:174]
    settled_env = true

[Phase 7 — Solve]
23. Challenge.solve()                                                   [BaseChallenge.sol:40]
    → _verify(learner, seed)                                            [BaseChallenge.sol:45]
        → CinderBundle.routeAnchor(learner)                            [CinderFoundry.sol:47]
            _entryAnchor(operator): operator.code.length > 0 ✓        [CinderBundle.sol:56-60]
            _participantAnchor: learner matches all modules; operator matches all ✓ [CinderBundle.sol:62-74]
            _envelopeAnchor: settled=true, all echoes non-zero ✓       [CinderBundle.sol:76-99]
            _programAnchor: settled=true, observedMask==surveyNote ✓   [CinderBundle.sol:101-128]
            _reservationAnchor: settled=true, create2Matched=true ✓    [CinderBundle.sol:130-159]
            _couplingAnchor: three addresses pairwise distinct ✓       [CinderBundle.sol:161-200]
            → returns non-zero bytes32
    → solvedByLearner[learner] = true                                   [BaseChallenge.sol:46]
    → Challenge.isSolved() returns true                                 [Challenge.sol:17-19]

Asset impact: solvedByLearner[challenger] = true → isSolved() = true ✓
Key evidence: BaseChallenge.sol:66 (seed deterministic), CinderEnvelope.sol:61-69 (all tickets deterministic)
```

---

### S-02: Program Runtime XOR-Responder — Opcode Whitelist Analysis

```
Scenario: Deploy a ≤96-byte runtime that satisfies the XOR probe contract
          without using forbidden opcodes (no SLOAD, no ADDRESS).

Whitelist (CinderProgram.sol:193-204):
  Allowed: STOP(0x00), arith/logic 0x01-0x1D (includes XOR=0x18), SHA3(0x20),
           CALLDATALOAD(0x35), CALLDATASIZE(0x36), CALLDATACOPY(0x37),
           POP(0x50), MLOAD(0x51), MSTORE(0x52), MSTORE8(0x53),
           JUMP(0x56), JUMPI(0x57), JUMPDEST(0x5B), PUSH0(0x5F),
           PUSH1-PUSH32(0x60-0x7F), DUP1-16(0x80-0x8F), SWAP1-16(0x90-0x9F),
           RETURN(0xF3), REVERT(0xFD)
  Forbidden (relevant): ADDRESS(0x30), SLOAD(0x54), CALL(0xF1), STATICCALL(0xFA)

surveyNote_prog is SET before deployRuntime is called (surveyProgram sets it).
→ surveyNote_prog is a known constant at authoring time.
→ embed as PUSH32 in runtime bytecode.

Required probe responses:
  probe(anchorA)          → anchorA XOR surveyNote_prog                 [CinderProgram.sol:117]
  probe(anchorB)          → anchorB XOR observedMask                    [CinderProgram.sol:137]
                            observedMask == surveyNote_prog confirmed    [CinderProgram.sol:120-121]
  probe(anchorA XOR anchorB) → (anchorA XOR anchorB) XOR surveyNote_prog [CinderProgram.sol:165]

All three have the form: input XOR surveyNote_prog
→ single bytecode handles all three probes.

Minimal runtime bytecode (45 bytes):
  Offset  Hex            Mnemonic
  00      60 00          PUSH1 0x00
  02      35             CALLDATALOAD       ; [probeWord]
  03      7F <32 bytes>  PUSH32 <surveyNote_prog>  ; 33 bytes; [probeWord, surveyNote]
  24      18             XOR                ; [probeWord XOR surveyNote]
  25      60 00          PUSH1 0x00
  27      52             MSTORE
  28      60 20          PUSH1 0x20
  2A      60 00          PUSH1 0x00
  2C      F3             RETURN

Opcode check: 0x60✓ 0x35✓ 0x7F✓ 0x18✓ 0x52✓ 0xF3✓ — all whitelisted
Size: 45 bytes ✓  (maxRuntimeSize = 96, CinderProgram.sol:40)

PUSH data skip verified: scanner checks op in 0x60-0x7F → skips next (op-0x5F) bytes [CinderProgram.sol:179-183]
→ PUSH32's 32 data bytes are not scanned as opcodes; no whitelist bypass via data smuggling.

Distinctness for finalizeProgram [CinderProgram.sol:166]:
  joinedEcho = (anchorA XOR anchorB) XOR surveyNote
  mirrorEcho = anchorB XOR surveyNote
  joinedEcho != mirrorEcho  iff  anchorA != 0
  anchorA = keccak256(seed, "CINDER_PROG_A") — non-zero with overwhelming probability ✓

Path: deployRuntime(45-byte runtime, receipt) → _scanRuntimeShape passes → deployed
Evidence: CinderProgram.sol:40 (maxRuntimeSize), CinderProgram.sol:175-205 (whitelist),
          CinderProgram.sol:116-118 (probe expected value)
```

---

### S-03: Reservation Runtime — No Opcode Restriction + CREATE2 Self-Address

```
Scenario: Reservation probe responses embed deployedRuntime (own address).
          Apparent circularity: address needed to author bytecode,
          bytecode hash needed to predict address via CREATE2.

Key evidence: deployRuntime calls _scanRuntimeShape()   [CinderProgram.sol:88]
              deployReserved has NO equivalent call     [CinderReservation.sol:111-130]
→ ADDRESS(0x30) opcode unrestricted in reservation runtime.

Expected probe responses:
  probe(primaryProbe)   → keccak256(primaryProbe, surveyNote_res, deployedRuntime_res, 0x11) [CinderReservation.sol:145]
  probe(secondaryProbe) → keccak256(secondaryProbe, surveyNote_res, deployedRuntime_res, 0x22) [CinderReservation.sol:163]
  probe(primaryProbe XOR secondaryProbe) → keccak256(joinedProbe, surveyNote_res, deployedRuntime_res, 0x33) [CinderReservation.sol:191]

Approach A — ADDRESS opcode (S-03 core mechanism):
  surveyNote_res is known at authoring time → embed as PUSH32 constant.
  primaryProbe, secondaryProbe are known → embed as constants for suffix selection.
  At probe time: ADDRESS opcode returns own deployed address (= stagedPredicted).
  Runtime computes keccak256(calldataload(0), surveyNote_res, ADDRESS(), suffix).
  No circularity: creation code is fixed once surveyNote_res known;
  CREATE2 address is predicted from keccak256(creationCode); then address is embedded only at runtime.

Approach B — Precomputed switch table (leverages CREATE2 determinism directly):
  All three response hashes are computable before deployment using predicted_addr.
  Runtime embeds (probeWord → responseHash) as three JUMPI-based switch cases.
  Opcode-free from ADDRESS; only CALLDATALOAD, EQ, JUMPI, PUSH32, RETURN needed.

confirmPrediction verification [CinderReservation.sol:96-109]:
  address = keccak256(0xff ++ address(reservation) ++ stagedSalt ++ keccak256(creationCode))[12:]
  [CinderReservation.sol:201-204]
  This is standard EIP-1014 CREATE2 address formula.
  If initHash matches creationCode → predicted == deployed → no revert ✓

Distinctness for finalizeReservation [CinderReservation.sol:192]:
  mirrorEcho = keccak256(secondaryProbe, surveyNote_res, addr, 0x22)
  joinedEcho = keccak256(primaryProbe XOR secondaryProbe, surveyNote_res, addr, 0x33)
  Different pre-images (different first and last fields) → different hashes ✓

Path: surveyManifest → stageReservation(salt, predicted_addr, keccak256(creationCode), ...) →
      confirmPrediction → deployReserved(creationCode, receipt) → runtime at predicted_addr
Evidence: CinderReservation.sol:111 (no opcode scan), CinderReservation.sol:201-204 (CREATE2 formula)
```

---

## Key Structural Observations

### Ticket Asymmetry: CinderEnvelope vs CinderProgram

`stageCreation` ticket uses `seed` as first field:
```
CinderEnvelope.sol:67:
  keccak256(seed, learner, operator, surveyNote, creationHash, memo, nextNonce, "CINDER_ENV_STAGE")
```

`stageRuntime` ticket uses `address(this)` (module address) as first field:
```
CinderProgram.sol:69:
  keccak256(address(this), learner, operator, surveyNote, runtimeHash, memo, nextNonce, "CINDER_PROG_STAGE")
```

Both fields are fully knowable off-chain. No security impact, but solver must use the correct field per module when computing tickets.

### Cross-Module Ordering Dependency Graph

```
                    ┌─ surveyArtifact ─┐
                    ├─ surveyProgram   ─┼─ (all three required before any staging)
                    └─ surveyManifest  ─┘

stageRuntime     requires: reservation.surveyNote != 0   [CinderProgram.sol:61]
stageReservation requires: envelope.surveyNote != 0      [CinderReservation.sol:72]
stageCreation    requires: program.surveyNote != 0       [CinderEnvelope.sol:59]

openObservation  requires: envelope.deployedArtifact != 0   [CinderProgram.sol:104]
armReview        requires: reservation.predictionAnchor != 0 [CinderEnvelope.sol:99]
reviewPrimary    requires: program.deployedRuntime != 0     [CinderReservation.sol:135]

finalizeProgram     requires: envelope.reviewAnchor != 0
                    AND        reservation.predictionAnchor != 0  [CinderProgram.sol:148-149]
finalizeReservation requires: envelope.reviewAnchor != 0
                    AND        program.observeAnchor != 0          [CinderReservation.sol:174-175]
consolidateEnvelope requires: program.observeAnchor != 0
                    AND        reservation.reviewAnchor != 0       [CinderEnvelope.sol:156-157]
```

### `isSolved()` Reachability Confirmation

```
Challenge.isSolved()                                                    [Challenge.sol:17-19]
  returns challenger != address(0) && solvedByLearner[challenger]

solvedByLearner[learner] = true set in BaseChallenge.solve()           [BaseChallenge.sol:46]
  iff _verify() returns true
  iff CinderBundle.routeAnchor(learner) != bytes32(0)                  [CinderFoundry.sol:47]
  iff all six sub-anchors return non-zero:                             [CinderBundle.sol:23-54]
    _entryAnchor        → operator has code, is non-zero              [CinderBundle.sol:56-60]
    _participantAnchor  → learner/operator consistent across modules   [CinderBundle.sol:62-74]
    _envelopeAnchor     → settled + all echoes set                    [CinderBundle.sol:76-99]
    _programAnchor      → settled + observedMask == surveyNote        [CinderBundle.sol:101-128]
    _reservationAnchor  → settled + create2Matched                    [CinderBundle.sol:130-159]
    _couplingAnchor     → three deployed contracts pairwise distinct  [CinderBundle.sol:161-200]

✓ isSolved() is reachable via the S-01 complete execution path.
```

---

## Dead Ends

### `bindPeers()` — not exploitable (S-04)
Reason: `CinderFactory.deploy()` calls `bindPeers()` on all three modules atomically within the same transaction as their creation; no intermediate block exists for a front-run.
Evidence: CinderFactory.sol:30-32

### `_bindOperator()` first-call race — not exploitable (S-05)
Reason: Every function that invokes `_bindOperator()` carries `learnerOriginOnly`, which requires `tx.origin == learner`. A third party cannot supply the learner's EOA as tx.origin.
Evidence: CinderRoute.sol:16-18, CinderEnvelope.sol:47-48, CinderProgram.sol:49-50, CinderReservation.sol:52-53

### CREATE2 salt reuse — not exploitable
Reason: `usedSalt[stagedSalt]` is checked in `deployReserved` and prevents re-deployment at the same address.
Evidence: CinderReservation.sol:38, CinderReservation.sol:115

### Reentrancy via `_probe()` — not applicable
Reason: All three modules' `_probe()` implementations use `staticcall`, which cannot modify state; no re-entrancy vector exists.
Evidence: CinderEnvelope.sol:189, CinderProgram.sol:228, CinderReservation.sol:213

### Re-initialization via `initializeLearner()` — not exploitable
Reason: Second call short-circuits (`initialized[learner] == true`) and returns the existing seed without re-deploying modules; `tx.origin == learner` still required.
Evidence: BaseChallenge.sol:30-37
