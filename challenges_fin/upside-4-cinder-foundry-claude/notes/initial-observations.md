# Initial Observations — CinderFoundry

## 1. File Structure

| File | Role |
|------|------|
| `Challenge.sol` | Entry point; inherits CinderFoundry; defines `register()` and `isSolved()` |
| `BaseChallenge.sol` | Abstract base; manages learner registration, initialization, solve flow |
| `CinderFoundry.sol` | Core challenge logic; deploys modules via factory, implements `_init` / `_verify` |
| `CinderFactory.sol` | Deploys Envelope + Program + Reservation + Bundle per learner |
| `CinderBundle.sol` | Aggregates state checks; `routeAnchor()` is the final verification gate |
| `CinderEnvelope.sol` | Module 1: deploy an artifact contract (up to 1024 bytes, regular CREATE) |
| `CinderProgram.sol` | Module 2: deploy a runtime contract (max 96 bytes, opcode whitelist, CREATE) |
| `CinderReservation.sol` | Module 3: deploy a runtime contract via CREATE2 with pre-predicted address |
| `CinderRoute.sol` | Abstract base for all three modules; enforces `learnerOriginOnly` and `_bindOperator` |
| `CinderInterfaces.sol` | View interfaces for Envelope, Program, Reservation |
| `CinderForgeHelper.sol` | Thin factory helpers used internally by CinderFactory |
| `IChallenge.sol` | Standard challenge interface |

---

## 2. Success Condition

```solidity
// Challenge.sol:17-19
function isSolved() external view returns (bool) {
    return challenger != address(0) && solvedByLearner[challenger];
}
```

`solvedByLearner[challenger]` becomes `true` via `BaseChallenge.solve()` (BaseChallenge.sol:40-51),
which calls `_verify(learner, seed)`.

`_verify` in `CinderFoundry.sol:43-48` passes when ALL of:
1. `bundle != address(0)` — learner's bundle contract exists
2. `_hasComponents(learner)` — envelope, program, reservation are all non-zero
3. `CinderBundle(bundle).routeAnchor(learner) != bytes32(0)`

**Core goal:** Make `routeAnchor(learner)` return a non-zero value by fully settling all three modules.

---

## 3. `routeAnchor()` Decomposition

`CinderBundle.routeAnchor()` (CinderBundle.sol:23-54) returns non-zero only when all six sub-checks pass:

| Sub-check | Key condition |
|-----------|--------------|
| `_entryAnchor` | `operator` is non-zero AND is a deployed contract (has code) |
| `_participantAnchor` | All three modules agree on the same `learner` and `operator` |
| `_envelopeAnchor` | Envelope: artifact deployed, `sizedOk`, all echoes set, `settled == true` |
| `_programAnchor` | Program: runtime deployed, whitelist ok, probes passed, `settled == true` |
| `_reservationAnchor` | Reservation: CREATE2 matched, probes passed, `settled == true` |
| `_couplingAnchor` | Modules cross-wired correctly; all three deployed contracts are distinct addresses |

---

## 4. System Architecture

```
Challenge (learner EOA as tx.origin)
  └── CinderFoundry
        └── CinderFactory.deploy(learner, seed)
              ├── CinderEnvelopeForge.create()    → CinderEnvelope
              ├── CinderProgramForge.create()     → CinderProgram
              ├── CinderReservationForge.create() → CinderReservation
              └── new CinderBundle(learner, envelope, program, reservation)

Each learner gets an isolated set of four contracts bound to their address.
CinderBundle is pure read-only; it calls view functions across the three modules.
```

---

## 5. Authentication Model (CinderRoute)

`CinderRoute.sol` enforces two invariants on every state-mutating call to any module:

```solidity
// learnerOriginOnly modifier (CinderRoute.sol:16-18)
if (tx.origin != learner) revert LearnerOriginOnly(learner, tx.origin);

// _bindOperator (CinderRoute.sol:21-28)
// 1. msg.sender must be a contract (not an EOA, msg.sender != tx.origin, code.length > 0)
// 2. operator is set to msg.sender on the first call
// 3. all subsequent calls must come from the same operator address
```

**Consequence:** The learner must call an **intermediate operator contract**, which then calls the modules.
`tx.origin` is the learner EOA; `msg.sender` is the operator contract.
The operator is permanently locked to the first contract that calls any module function.

---

## 6. Module State Machines

### CinderEnvelope — 7 steps
1. `surveyArtifact(binder)` — sets `surveyNote`, `stateAnchor` (CinderEnvelope.sol:47-54)
2. `stageCreation(creationHash, memo, ticket)` — requires `program.surveyNote != 0` (CinderEnvelope.sol:56-74)
3. `deployArtifact(creationCode, receipt)` — deploys artifact via `CREATE`; sets `sizedOk = (0 < size <= 1024)` (CinderEnvelope.sol:76-94)
4. `armReview(memo, ticket)` — requires `reservation.predictionAnchor != 0` (CinderEnvelope.sol:96-117)
5. `samplePrimary(receipt)` — probes artifact with `primarySigil`; verifies response (CinderEnvelope.sol:119-134)
6. `sampleMirror(receipt)` — probes artifact with `secondarySigil` (CinderEnvelope.sol:136-151)
7. `consolidateEnvelope(receipt)` — probes with `joinedSigil`; requires `program.observeAnchor != 0` AND `reservation.reviewAnchor != 0`; sets `settled = true` (CinderEnvelope.sol:153-180)

### CinderProgram — 6 steps
1. `surveyProgram(binder)` — sets `surveyNote`, `stateAnchor` (CinderProgram.sol:49-56)
2. `stageRuntime(runtimeHash, memo, ticket)` — requires `reservation.surveyNote != 0` (CinderProgram.sol:58-76)
3. `deployRuntime(runtimeCode, receipt)` — opcode-scanned, max 96 bytes, wrapped in creation boilerplate (CinderProgram.sol:78-99)
4. `openObservation(memo, ticket)` — requires `envelope.deployedArtifact != 0`; probes runtime with `anchorA` (CinderProgram.sol:101-126)
5. `captureMirror(receipt)` — probes runtime with `anchorB` (CinderProgram.sol:128-143)
6. `finalizeProgram(receipt)` — probes with `anchorA XOR anchorB`; requires `envelope.reviewAnchor != 0` AND `reservation.predictionAnchor != 0`; sets `settled = true` (CinderProgram.sol:145-173)

### CinderReservation — 7 steps
1. `surveyManifest(binder)` — sets `surveyNote`, `stateAnchor` (CinderReservation.sol:52-59)
2. `stageReservation(userSalt, predictedAddress, initHash, memo, ticket)` — requires `envelope.surveyNote != 0` (CinderReservation.sol:61-94)
3. `confirmPrediction(receipt)` — verifies CREATE2 address matches prediction; sets `predictionAnchor` (CinderReservation.sol:96-109)
4. `deployReserved(creationCode, receipt)` — deploys via `CREATE2`; asserts actual address == `stagedPredicted` (CinderReservation.sol:111-130)
5. `reviewPrimary(receipt)` — requires `program.deployedRuntime != 0`; probes runtime with `primaryProbe` (CinderReservation.sol:132-152)
6. `reviewMirror(receipt)` — probes runtime with `secondaryProbe` (CinderReservation.sol:154-169)
7. `finalizeReservation(receipt)` — probes with `joinedProbe`; requires `envelope.reviewAnchor != 0` AND `program.observeAnchor != 0`; sets `settled = true` (CinderReservation.sol:171-199)

---

## 7. Cross-Module Ordering Dependencies

| Precondition | Blocks |
|-------------|--------|
| `program.surveyNote != 0` | `envelope.stageCreation` |
| `reservation.surveyNote != 0` | `program.stageRuntime` |
| `envelope.surveyNote != 0` | `reservation.stageReservation` |
| `reservation.predictionAnchor != 0` | `envelope.armReview`, `program.finalizeProgram` |
| `envelope.deployedArtifact != 0` | `program.openObservation` |
| `program.deployedRuntime != 0` | `reservation.reviewPrimary` |
| `envelope.reviewAnchor != 0` | `program.finalizeProgram`, `reservation.finalizeReservation` |
| `program.observeAnchor != 0` | `reservation.finalizeReservation`, `envelope.consolidateEnvelope` |
| `reservation.reviewAnchor != 0` | `envelope.consolidateEnvelope` |

**Valid execution order:**
```
[1] surveyArtifact, surveyProgram, surveyManifest   (all independent)
[2] stageReservation, stageRuntime, stageCreation   (all after step 1)
[3] confirmPrediction (Res)
[4] deployReserved (Res), deployRuntime (Prog), deployArtifact (Env)
[5] armReview (Env), openObservation (Prog)
[6] samplePrimary, sampleMirror (Env)
[7] captureMirror (Prog)
[8] reviewPrimary, reviewMirror (Res)
[9] finalizeProgram (Prog), finalizeReservation (Res)
[10] consolidateEnvelope (Env)
[11] Challenge.solve()
```

---

## 8. Probe Mechanism & Required Bytecodes

### Envelope artifact (deployed via `deployArtifact`, regular CREATE, max 1024 bytes, no opcode restriction)

Called via `deployedArtifact.staticcall(abi.encode(probeWord))`:

| Calling function | probeWord | Expected response |
|-----------------|-----------|-------------------|
| `samplePrimary` | `primarySigil` | `keccak256(abi.encodePacked(primarySigil, surveyNote_env, bytes1(0x11)))` |
| `sampleMirror` | `secondarySigil` | `keccak256(abi.encodePacked(secondarySigil, surveyNote_env, bytes1(0x22)))` |
| `consolidateEnvelope` | `primarySigil XOR secondarySigil` | `keccak256(abi.encodePacked(joinedSigil, surveyNote_env, bytes1(0x33)))` |

All three response values are computable off-chain before `deployArtifact` (surveyNote is known).
A static lookup table in bytecode is sufficient.

### Program runtime (deployed via `deployRuntime`, opcode whitelist, max 96 bytes)

Called via `deployedRuntime.staticcall(abi.encode(probeWord))`:

| Calling function | probeWord | Expected response |
|-----------------|-----------|-------------------|
| `openObservation` | `anchorA` | `anchorA XOR surveyNote_prog` |
| `captureMirror` | `anchorB` | `anchorB XOR surveyNote_prog` |
| `finalizeProgram` | `anchorA XOR anchorB` | `(anchorA XOR anchorB) XOR surveyNote_prog` |

Pattern: always `input XOR surveyNote_prog`. `surveyNote_prog` is known before `deployRuntime`, so it is **embedded as a constant** in the bytecode.

Minimal bytecode (~45 bytes):
```asm
PUSH1 0x00
CALLDATALOAD        ; load 32-byte probeWord from calldata
PUSH32 <surveyNote> ; 33 bytes — known constant
XOR                 ; 0x18
PUSH1 0x00
MSTORE
PUSH1 0x20
PUSH1 0x00
RETURN
```

### Reservation runtime (deployed via `deployReserved`, CREATE2, no opcode restriction)

Called via `deployedRuntime.staticcall(abi.encode(probeWord))`:

| Calling function | probeWord | Expected response |
|-----------------|-----------|-------------------|
| `reviewPrimary` | `primaryProbe` | `keccak256(abi.encodePacked(primaryProbe, surveyNote_res, deployedRuntime, bytes1(0x11)))` |
| `reviewMirror` | `secondaryProbe` | `keccak256(abi.encodePacked(secondaryProbe, surveyNote_res, deployedRuntime, bytes1(0x22)))` |
| `finalizeReservation` | `primaryProbe XOR secondaryProbe` | `keccak256(abi.encodePacked(joinedProbe, surveyNote_res, deployedRuntime, bytes1(0x33)))` |

`deployedRuntime` is the **address of the reservation runtime contract itself**.
This address is not known at bytecode-authoring time, but:
- The `ADDRESS` (0x30) opcode is available (no whitelist restriction for reservation runtime)
- The bytecode calls `ADDRESS` at runtime to obtain its own address
- CREATE2 ensures the predicted address equals the actual deployed address — no circular dependency

The runtime: reads probeWord from calldata, calls ADDRESS for self-address, selects the correct tag (0x11/0x22/0x33) by comparing probeWord against the three known probe constants, then returns the keccak256 hash.

---

## 9. CinderProgram Opcode Whitelist

Allowed (CinderProgram.sol:193-204):
- **Control flow:** `STOP`(00), `JUMP`(56), `JUMPI`(57), `JUMPDEST`(5B), `PUSH0`(5F)
- **Calldata/memory:** `CALLDATALOAD`(35), `CALLDATASIZE`(36), `CALLDATACOPY`(37), `POP`(50), `MLOAD`(51), `MSTORE`(52), `MSTORE8`(53)
- **Arithmetic/bitwise:** 0x01–0x1D (ADD, SUB, MUL, DIV, SDIV, MOD, SMOD, ADDMOD, MULMOD, EXP, SIGNEXTEND, LT, GT, SLT, SGT, EQ, ISZERO, AND, OR, XOR, NOT, BYTE, SHL, SHR, SAR)
- **Hash:** `SHA3`/`KECCAK256`(20)
- **Stack:** `DUP1–DUP16`(80–8F), `SWAP1–SWAP16`(90–9F)
- **Output:** `RETURN`(F3), `REVERT`(FD)
- **Push:** `PUSH1–PUSH32`(60–7F) — handled in scanner with length skip

**Forbidden (notable):** ADDRESS(30), SLOAD(54), SSTORE(55), CALL(F1), DELEGATECALL(F4), STATICCALL(FA), CREATE(F0), CREATE2(F5), SELFBALANCE(47), CALLER(33), etc.

---

## 10. Initial Hypotheses

| # | Hypothesis | Confidence |
|---|-----------|-----------|
| H-1 | This is a construction puzzle: attacker must implement an operator contract and three probe bytecodes correctly | High |
| H-2 | Program runtime bytecode embeds `surveyNote_prog` as a constant for XOR computation | High |
| H-3 | Reservation runtime uses `ADDRESS` opcode to self-reference in SHA3 computations | High |
| H-4 | All tickets and memos are deterministic — fully computable from seed, learner, operator, nonces | High |
| H-5 | `bindPeers()` has no access control — callable by anyone when modules are freshly deployed | Low risk (factory calls it immediately in same transaction) |
| H-6 | `Challenge.register()` uses `tx.origin` for both `challenger` and `registeredByLearner` — only one registration per contract instance | Confirmed |

---

## 11. Unresolved Items

- [ ] Exact bytecode for all three probe contracts needs to be authored (especially reservation runtime's branch logic for tag selection)
- [ ] Confirm that `_buildCreationCode` wrapper in CinderProgram uses correct CODECOPY offset (12 bytes prefix — matches by inspection)
- [ ] Verify that `couplingAnchor` distinctness checks are always met when deploying three independent contracts with different CREATE/CREATE2 calls
- [ ] Confirm whether `binder` values in survey calls have any constraints, or are fully free inputs
