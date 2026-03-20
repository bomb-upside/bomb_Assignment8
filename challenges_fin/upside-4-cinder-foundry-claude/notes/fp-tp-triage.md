# FP / TP Triage: upside-4-cinder-foundry

## Classification Table

| # | Scenario | Classification | Primary Evidence | Notes |
|---|----------|----------------|-----------------|-------|
| 1 | S-01: Full construction path (primary solve) | **TP** | BaseChallenge.sol:66; CinderEnvelope.sol:61-69; CinderProgram.sol:63-70; CinderReservation.sol:74-87 | Airtight logical proof; 23-step path fully traced with every prerequisite verified |
| 2 | S-02: Program runtime XOR-responder | **TP** | CinderProgram.sol:179 (PUSH32 whitelisted); CinderProgram.sol:193-204 (XOR=0x18 whitelisted); CinderProgram.sol:40 (96-byte cap) | Required sub-mechanism of S-01; 45-byte bytecode spec verified opcode-by-opcode |
| 3 | S-03: Reservation runtime self-address via ADDRESS opcode | **TP** | CinderReservation.sol:111-130 (no opcode scan); CinderReservation.sol:201-204 (CREATE2 formula) | Required sub-mechanism of S-01; ADDRESS opcode breaks apparent circularity |
| 4 | S-04: `bindPeers()` front-run race | **FP** | CinderFactory.sol:30-32 — `bindPeers()` called atomically in same tx as module creation | Zero mempool window; single atomic transaction |
| 5 | S-05: Operator lock hijack via first-call race | **FP** | CinderRoute.sol:16-18 — `learnerOriginOnly` enforces `tx.origin == learner` on every survey call | Third party cannot supply learner's EOA as tx.origin |
| 6 | S-06: `couplingAnchor` distinctness invariant violation | **FP** | CinderBundle.sol:182-184; three distinct deployers guarantee natural address distinctness | Informational design constraint; not an attack surface |

---

## TP Details

### S-01 — Full Construction Path (Primary Solve)

**Entry point**: `Challenge.register()` (initial); `Challenge.solve()` (final)
**Intermediate entry points**: `surveyArtifact`, `stageCreation`, `deployArtifact`, `armReview`, `samplePrimary`, `sampleMirror`, `consolidateEnvelope` (Envelope); `surveyProgram`, `stageRuntime`, `deployRuntime`, `openObservation`, `captureMirror`, `finalizeProgram` (Program); `surveyManifest`, `stageReservation`, `confirmPrediction`, `deployReserved`, `reviewPrimary`, `reviewMirror`, `finalizeReservation` (Reservation) — all via operator contract with `tx.origin == learner`

**TP checklist**:
- [x] **Entry point callable by attacker**: `Challenge.register()` is external with no auth beyond `challenger == address(0)` (Challenge.sol:10); all subsequent calls require only `tx.origin == learner`, satisfied by the registered learner EOA
- [x] **Logical proof is airtight**: 23-step end-to-end path traced with code references for every step in static-findings.md; no step has an unsatisfiable precondition
- [x] **Impact is concrete**: `solvedByLearner[learner]` set to `true` (BaseChallenge.sol:46) after `_verify()` confirms all six sub-anchors non-zero
- [x] **Impact reaches `isSolved()`**: `Challenge.isSolved()` returns `challenger != address(0) && solvedByLearner[challenger]` (Challenge.sol:17-19); both conditions satisfied after registration + solve
- [x] **No blocking condition remains**: `learnerOriginOnly` is satisfied by the learner's own EOA; all ticket/memo values are `keccak256` of fully public inputs — no secret randomness blocks off-chain derivation (BaseChallenge.sol:66, CinderEnvelope.sol:61-69)

**Key static evidence**:
- Seed is fully deterministic: `keccak256(chainid, challenge_addr, learner, "CinderFoundry")` — BaseChallenge.sol:66
- All tickets fully derivable off-chain: no secret component — CinderEnvelope.sol:61-69, CinderProgram.sol:63-70, CinderReservation.sol:74-87
- `isSolved()` reachability confirmed: `routeAnchor` → six sub-anchors → `solvedByLearner = true` — CinderFoundry.sol:43-48, CinderBundle.sol:23-54

---

### S-02 — Program Runtime XOR-Responder (sub-mechanism of S-01)

**Entry point**: `CinderProgram.deployRuntime(runtimeCode, receipt)` — called via operator contract with `tx.origin == learner`

**TP checklist**:
- [x] **Entry point callable by attacker**: `deployRuntime` is external, `learnerOriginOnly` satisfied by learner EOA (CinderProgram.sol:78)
- [x] **Logical proof is airtight**: `surveyNote_prog` is set before `deployRuntime` is called; it is a known constant at bytecode authoring time; a 45-byte XOR responder using only whitelisted opcodes is fully specified byte-by-byte in static-findings.md
- [x] **Impact is concrete**: `deployedRuntime_prog` set; `runtimeWhitelistOk = true`; all three probe queries answered correctly
- [x] **Impact reaches `isSolved()`**: required for `_programAnchor` to pass in `routeAnchor` (CinderBundle.sol:101-128)
- [x] **No blocking condition remains**: all opcodes in the 45-byte design (`0x60`, `0x35`, `0x7F`, `0x18`, `0x52`, `0xF3`) are whitelisted (CinderProgram.sol:193-204); size 45 bytes ≤ 96-byte cap (CinderProgram.sol:40); PUSH data skip correctly handled so data bytes are not re-scanned (CinderProgram.sol:179-183)

**Key static evidence**:
- PUSH32 (0x7F) whitelisted — CinderProgram.sol:179 (`0x60 <= op <= 0x7F` branch)
- XOR (0x18) whitelisted — CinderProgram.sol:193 (`0x01 <= op <= 0x1D` range)
- All three probe forms reduce to `input XOR surveyNote_prog` — CinderProgram.sol:117, 137, 165
- Distinctness: `joinedEcho != mirrorEcho` iff `anchorA != 0`; `anchorA = keccak256(seed, "CINDER_PROG_A")` — non-zero with overwhelming probability (CinderProgram.sol:166)

---

### S-03 — Reservation Runtime Self-Address via ADDRESS Opcode (sub-mechanism of S-01)

**Entry point**: `CinderReservation.deployReserved(creationCode, receipt)` — called via operator contract with `tx.origin == learner`

**TP checklist**:
- [x] **Entry point callable by attacker**: `deployReserved` is external, `learnerOriginOnly` satisfied (CinderReservation.sol:111)
- [x] **Logical proof is airtight**: `deployReserved` has no `_scanRuntimeShape` call (CinderReservation.sol:111-130 vs CinderProgram.sol:88); ADDRESS (0x30) is unrestricted; `surveyNote_res` is known at authoring time; CREATE2 address is deterministically predictable before deployment; ADDRESS opcode at probe time returns the correctly deployed address — no circularity
- [x] **Impact is concrete**: `deployedRuntime_res` set; `create2Matched = true`; `settled_res = true` after `finalizeReservation`
- [x] **Impact reaches `isSolved()`**: required for `_reservationAnchor` to pass in `routeAnchor` (CinderBundle.sol:130-159)
- [x] **No blocking condition remains**: no opcode whitelist on `deployReserved` (confirmed by absence of `_scanRuntimeShape` call); CREATE2 address formula is standard EIP-1014 — fully deterministic (CinderReservation.sol:201-204); distinctness condition satisfied by different pre-images (CinderReservation.sol:192)

**Key static evidence**:
- No opcode scanner on `deployReserved` — CinderReservation.sol:111-130 (compare CinderProgram.sol:88 which has `_scanRuntimeShape`)
- CREATE2 address formula: `keccak256(0xff ++ address(reservation) ++ stagedSalt ++ keccak256(creationCode))[12:]` — CinderReservation.sol:201-204
- Probe expectations embed `deployedRuntime_res` (own address) — CinderReservation.sol:145, 163, 191

---

## FP Details

### S-04 — `bindPeers()` Front-Run Race

**Blocking reason**: `CinderFactory.deploy()` calls `bindPeers()` on all three modules within the same transaction as their creation — CinderFactory.sol:30-32. Module creation and peer binding are atomic; there is no intermediate block in which an attacker could front-run the call.
**Confirmation**: `bindPeers` carries no `msg.sender` check (CinderEnvelope.sol:41-45), but the deployment transaction provides zero window for mempool interception — creation and binding happen atomically in the same tx.
**Status**: FP — discard

---

### S-05 — Operator Lock Hijack via First-Call Race

**Blocking reason**: Every function that triggers `_bindOperator()` — `surveyArtifact`, `surveyProgram`, `surveyManifest` — carries the `learnerOriginOnly` modifier which enforces `tx.origin == learner` (CinderRoute.sol:16-18). A third-party contract cannot satisfy this check without the learner's private key.
**Confirmation**: Even though `_bindOperator()` itself has no allowlist (CinderRoute.sol:21-28), the outer `learnerOriginOnly` guard makes it impossible for a non-learner to reach `_bindOperator()` on any of the three survey functions (CinderEnvelope.sol:47-48, CinderProgram.sol:49-50, CinderReservation.sol:52-53).
**Status**: FP — discard

---

### S-06 — `couplingAnchor` Distinctness Invariant Violation

**Blocking reason**: The three deployed probe contracts are created by three different deployer contracts using different mechanisms — `CinderEnvelope` uses CREATE, `CinderProgram` uses CREATE, `CinderReservation` uses CREATE2 — each with different deployer addresses or different initcodes, guaranteeing distinct deployed addresses in practice.
**Confirmation**: The check at CinderBundle.sol:182-184 is a correctness constraint the attacker must satisfy, not a vulnerability. It is naturally satisfied by the architecture and the requirement to deploy genuinely different probe contracts.
**Status**: FP (informational) — discard

---

## Inconclusive

*None. All six scenario candidates are fully classified.*

---

## Exploit Strategy

### Option A: Single orchestrated solve via S-01 (incorporating S-02 and S-03 as required sub-mechanisms)

S-01 is the complete solve path. It requires three probe contracts:
- **Envelope artifact** (no size/opcode restrictions beyond 1024 bytes): keccak-hash responder — takes `calldataload(0)` as probeWord, returns `keccak256(probeWord, surveyNote_env, suffix)` via SHA3 + RETURN
- **Program runtime** (S-02): 45-byte XOR responder — `CALLDATALOAD + PUSH32 <surveyNote_prog> + XOR + MSTORE + RETURN`; all opcodes whitelisted
- **Reservation runtime** (S-03): ADDRESS-based keccak responder — uses ADDRESS opcode to obtain own deployed address at probe time; returns `keccak256(probeWord, surveyNote_res, ADDRESS(), suffix)`; no opcode restriction

These are not independent exploit chains. They are the three probe contracts required by the single integrated solve path. All ticket/memo values are computable off-chain once the attacker has: learner address, seed (derived at registration), operator contract address, module addresses (via `components()`), and the deployed runtime addresses (CREATE2-predicted for Reservation; available post-deploy for Envelope and Program).

**Impact**: `solvedByLearner[challenger] = true` → `Challenge.isSolved()` returns `true`
**Complexity**: medium (bytecode authoring + off-chain ticket derivation); no exploit chaining across independent vulnerabilities required
**Decision**: Use Option A — S-01 is self-sufficient; S-04, S-05, S-06 are discarded as FPs.

**Proceed to**: Skill 6 (exploit development) with S-01 as the selected path, implementing:
1. Operator contract routing learner EOA calls to all three modules
2. Program runtime: 45-byte XOR responder (S-02)
3. Reservation runtime: ADDRESS-based keccak responder (S-03)
4. Envelope artifact: keccak-hash responder (no constraints)
5. Off-chain ticket/memo derivation script covering all 23 call parameters
