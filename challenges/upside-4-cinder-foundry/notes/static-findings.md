# Static Analysis Findings: upside-4-cinder-foundry

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | `registerLearner()`, `initializeLearner()`, `solve()` | `BaseChallenge` | Learner identity uses `tx.origin` rather than `msg.sender` (origin/sender split trust model) | `BaseChallenge.sol:21-23`, `BaseChallenge.sol:27-28`, `BaseChallenge.sol:41-42` | S-02 | Unverified |
| 2 | `_bindOperator()` (used by all route entrypoints) | `CinderRoute` | Any contract under same learner origin can become initial operator; authorization is shape-based, not role-based | `CinderRoute.sol:21-28` | S-02 | Unverified |
| 3 | `bindPeers()` (all modules) | `CinderEnvelope` / `CinderProgram` / `CinderReservation` | Public peer wiring has no caller authorization (one-time write only) | `CinderEnvelope.sol:41-45`, `CinderProgram.sol:43-47`, `CinderReservation.sol:46-50` | S-03 | Unverified |
| 4 | `deployArtifact()`, `deployRuntime()`, `deployReserved()` + `_probe()` | `CinderEnvelope` / `CinderProgram` / `CinderReservation` | User-supplied bytecode is deployed and later trusted via `staticcall` probe outputs | `CinderEnvelope.sol:76-87`, `188-191`; `CinderProgram.sol:78-93`, `227-230`; `CinderReservation.sol:111-124`, `212-215` | S-05 | Unverified |
| 5 | `solve()` -> `_verify()` -> `routeAnchor()` | `BaseChallenge` / `CinderFoundry` / `CinderBundle` | Solve path is public and only depends on route-state convergence (no secret/signature gate) | `BaseChallenge.sol:40-50`, `CinderFoundry.sol:43-48`, `CinderBundle.sol:23-54` | S-01, S-03 | Unverified |
| 6 | `register()` | `Challenge` | First-caller-wins global challenger slot can be griefed/front-run in open environment | `Challenge.sol:10-11` | S-01 | Unverified |

## Entry Point List

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| `register()` | `Challenge` | `external` | yes (`this.registerLearner`, `this.initializeLearner`) | one-time gate (`challenger == 0`) |
| `isSolved()` | `Challenge` | `external view` | no | none |
| `problemHash()` | `BaseChallenge` | `public pure` | no | none |
| `registerLearner()` | `BaseChallenge` | `external` | no | none (identity = `tx.origin`) |
| `initializeLearner()` | `BaseChallenge` | `external` | indirect yes (`_init` -> factory deploy) | registered learner required |
| `solve()` | `BaseChallenge` | `external` | indirect yes (`_verify` -> bundle call) | registered + initialized required |
| `isSolved(address)` | `BaseChallenge` | `external view` | no | none |
| `isRegistered(address)` | `BaseChallenge` | `external view` | no | none |
| `isInitialized(address)` | `BaseChallenge` | `external view` | no | none |
| `problemName()` | `CinderFoundry` | `public pure` | no | none |
| `problemHash()` | `CinderFoundry` | `public pure` | no | none |
| `targetAddress()` | `CinderFoundry` | `external view` | no | none |
| `deploy(address,bytes32)` | `CinderFactory` | `external` | yes (forge creates, module bind calls) | none |
| `create(address,bytes32)` | `CinderEnvelopeForge` | `external` | no (contract creation only) | none |
| `create(address,bytes32)` | `CinderProgramForge` | `external` | no (contract creation only) | none |
| `create(address,bytes32)` | `CinderReservationForge` | `external` | no (contract creation only) | none |
| `components()` | `CinderBundle` | `external view` | no | none |
| `routeAnchor(address)` | `CinderBundle` | `external view` | yes (many cross-module interface reads) | none |
| `bindPeers(address,address)` | `CinderEnvelope` | `external` | no | one-time state check only |
| `surveyArtifact(bytes32)` | `CinderEnvelope` | `external` | no | `learnerOriginOnly` + `_bindOperator` |
| `stageCreation(bytes32,bytes32,bytes32)` | `CinderEnvelope` | `external` | yes (`ICinderProgram.surveyNote`) | `learnerOriginOnly` + state gates |
| `deployArtifact(bytes,bytes32)` | `CinderEnvelope` | `external` | yes (`create`) | `learnerOriginOnly` + hash/state gates |
| `armReview(bytes32,bytes32)` | `CinderEnvelope` | `external` | yes (`ICinderReservation.predictionAnchor`) | `learnerOriginOnly` + state gates |
| `samplePrimary(bytes32)` | `CinderEnvelope` | `external` | yes (`staticcall` into deployed artifact) | `learnerOriginOnly` + state gates |
| `sampleMirror(bytes32)` | `CinderEnvelope` | `external` | yes (`staticcall` into deployed artifact) | `learnerOriginOnly` + state gates |
| `consolidateEnvelope(bytes32)` | `CinderEnvelope` | `external` | yes (module reads + `staticcall`) | `learnerOriginOnly` + state gates |
| `bindPeers(address,address)` | `CinderProgram` | `external` | no | one-time state check only |
| `surveyProgram(bytes32)` | `CinderProgram` | `external` | no | `learnerOriginOnly` + `_bindOperator` |
| `stageRuntime(bytes32,bytes32,bytes32)` | `CinderProgram` | `external` | yes (`ICinderReservation.surveyNote`) | `learnerOriginOnly` + state/hash gates |
| `deployRuntime(bytes,bytes32)` | `CinderProgram` | `external` | yes (`create`) | `learnerOriginOnly` + hash/whitelist gates |
| `openObservation(bytes32,bytes32)` | `CinderProgram` | `external` | yes (`ICinderEnvelope.deployedArtifact`, `staticcall`) | `learnerOriginOnly` + state/hash gates |
| `captureMirror(bytes32)` | `CinderProgram` | `external` | yes (`staticcall`) | `learnerOriginOnly` + state/hash gates |
| `finalizeProgram(bytes32)` | `CinderProgram` | `external` | yes (module reads + `staticcall`) | `learnerOriginOnly` + state/hash gates |
| `bindPeers(address,address)` | `CinderReservation` | `external` | no | one-time state check only |
| `surveyManifest(bytes32)` | `CinderReservation` | `external` | no | `learnerOriginOnly` + `_bindOperator` |
| `stageReservation(bytes32,address,bytes32,bytes32,bytes32)` | `CinderReservation` | `external` | yes (`ICinderEnvelope.surveyNote`) | `learnerOriginOnly` + state/hash gates |
| `confirmPrediction(bytes32)` | `CinderReservation` | `external` | no | `learnerOriginOnly` + state/hash gates |
| `deployReserved(bytes,bytes32)` | `CinderReservation` | `external` | yes (`create2`) | `learnerOriginOnly` + state/hash gates |
| `reviewPrimary(bytes32)` | `CinderReservation` | `external` | yes (`ICinderProgram.deployedRuntime`, `staticcall`) | `learnerOriginOnly` + state/hash gates |
| `reviewMirror(bytes32)` | `CinderReservation` | `external` | yes (`staticcall`) | `learnerOriginOnly` + state/hash gates |
| `finalizeReservation(bytes32)` | `CinderReservation` | `external` | yes (module reads + `staticcall`) | `learnerOriginOnly` + state/hash gates |

## Vulnerability Class Checklist

| Class | Assessment | Evidence |
|-------|------------|----------|
| Access Control | **Present risk** (`tx.origin` identity, public one-time `bindPeers`) | `BaseChallenge.sol:21-23`, `41-42`; `CinderRoute.sol:16-28`; `CinderEnvelope.sol:41-45` |
| Reentrancy | **Absent (from source)**: no value transfer/callback pattern before critical state updates | no `call{value:}` or token transfer paths in `source/` |
| Arithmetic | **Controlled use**: no unsafe math in state accounting; intentional XOR/hash logic only | e.g. `CinderProgram.sol:117-121`, `163-166`; `CinderReservation.sol:201-204` |
| Oracle / Price | **Absent** | no price/oracle dependency in files |
| Signature / Permit | **Absent** | no ECDSA/permit/deadline/nonce signature logic |
| Flash Loan | **Absent** | no lending/pool balance assumptions |
| Delegatecall / Proxy | **Absent** | no proxy/delegatecall pattern |
| ERC20 Quirks | **Absent** | no ERC20 interaction |
| Storage Collisions | **Absent (non-upgradeable layout)** | direct contracts, no proxy storage interleave |
| Randomness / Ordering | **Ordering-sensitive** challenge logic exists; no RNG used for security decisions | strict stage order in module routes |
| Trust Assumptions | **Present risk**: trust in attacker-supplied runtime/artifact probe behavior | `_probe` calls across modules |

## End-to-End Path Traces

### S-01: Public solve path via route-state convergence
1. Caller executes `Challenge.register()` once, setting `challenger = tx.origin`, then self-calls registration/init.
   - Evidence: `Challenge.sol:9-15`.
2. `initializeLearner()` calls `_init`, which deploys Envelope/Program/Reservation/Bundle addresses for that learner.
   - Evidence: `BaseChallenge.sol:26-35`, `CinderFoundry.sol:35-41`.
3. Learner-origin contract progresses module states until bundle predicates are nonzero.
   - Evidence: module route surfaces in `CinderEnvelope.sol:47-180`, `CinderProgram.sol:49-173`, `CinderReservation.sol:52-199`.
4. `solve()` checks registration/initialization and marks solved when `_verify()` (`routeAnchor != 0`) passes.
   - Evidence: `BaseChallenge.sol:42-47`, `CinderFoundry.sol:43-48`.
5. `Challenge.isSolved()` returns true iff challenger mapping entry is true.
   - Evidence: `Challenge.sol:17-18`.

Asset impact: `solvedByLearner[challenger]` set true.
Static result: Path is reachable from public entrypoints (no hidden secret identified in source). Status: **Unverified**.

### S-02: Origin/sender privilege split
1. Base lifecycle binds learner identity to `tx.origin`.
   - Evidence: `BaseChallenge.sol:21-23`, `27-28`, `41-42`.
2. Route functions require `tx.origin == learner` but reject EOAs (`msg.sender == tx.origin`), enforcing contract caller.
   - Evidence: `CinderRoute.sol:16-23`.
3. First accepted contract caller is latched as `operator`; mismatched future caller reverts.
   - Evidence: `CinderRoute.sol:23-28`.

Break/constraint: Must share same origin as learner; cross-origin takeover is blocked.
Static result: Privilege separation weakness exists conceptually, but exploitation scope is constrained to same-origin orchestration. Status: **Unverified**.

### S-03: Forced control through bundle aggregation
1. `solve()` delegates to `CinderFoundry._verify()`.
   - Evidence: `BaseChallenge.sol:45`, `CinderFoundry.sol:43-48`.
2. `_verify()` trusts `CinderBundle.routeAnchor(learner)` as final predicate.
   - Evidence: `CinderFoundry.sol:47`.
3. `routeAnchor()` derives output from many external reads across three modules and coupling checks.
   - Evidence: `CinderBundle.sol:62-200`.

Break/constraint: Any unsatisfied anchor returns zero, so state mismatch blocks solve.
Static result: End-to-end trust edge is real and central; exploitable only if attacker can satisfy all predicates. Status: **Unverified**.

### S-04: Deterministic status progression (control/status conflict)
1. Stage/deploy/finalize functions use deterministic hash-equality guards (`memo`, `ticket`, `receipt`) plus status checks.
   - Evidence: `CinderEnvelope.sol:61-69`, `81-83`, `101-113`; `CinderProgram.sol:63-71`, `84-87`, `106-114`; `CinderReservation.sol:74-87`, `100-101`, `117-119`.
2. No off-chain signature authority appears in these checks.
   - Evidence: same lines + absence of signature primitives in source.

Break/constraint: Any wrong sequence or mismatched precondition reverts early (`InvalidState`, `BadTicket`).
Static result: Logic is strict but fully deterministic from code-visible inputs; potential bypass-by-computation remains plausible. Status: **Unverified**.

### S-05: Trust boundary crossing via attacker-supplied code
1. User-provided bytecode is deployed in Envelope/Program/Reservation paths (`create`/`create2`).
   - Evidence: `CinderEnvelope.sol:85-87`, `CinderProgram.sol:90-93`, `CinderReservation.sol:122-124`.
2. Later checks use `staticcall` probes against those deployed addresses and trust returndata values.
   - Evidence: `CinderEnvelope.sol:188-191`, `CinderProgram.sol:227-230`, `CinderReservation.sol:212-215`.
3. Program route adds opcode whitelist and size cap before deploy.
   - Evidence: `CinderProgram.sol:82`, `175-205`.

Break/constraint: Program runtime whitelist significantly restricts arbitrary behavior on that branch.
Static result: Trust boundary exists in all three modules; practical exploitability depends on crafting probe-compliant bytecode under constraints. Status: **Unverified**.

## Dead Ends

### D-01: Pre-binding hijack of module peers via public `bindPeers()`
Reason: although `bindPeers()` lacks caller auth, factory deploy path binds peers immediately in same transaction as module creation.
Evidence: `CinderFactory.sol:25-33`; one-time guard in `CinderEnvelope.sol:42`, `CinderProgram.sol:44`, `CinderReservation.sol:47`.

### D-02: Direct EOA progression through route entrypoints
Reason: blocked by `_bindOperator()` requiring contract caller and rejecting EOA (`msg.sender == tx.origin` or no code).
Evidence: `CinderRoute.sol:22-23`.

### D-03: Cross-learner solve spoofing with wrong origin
Reason: participant and mapping checks are learner-specific and `routeAnchor(expectedOrigin)` requires `expectedOrigin == learner`.
Evidence: `CinderBundle.sol:66-73`; mapping use in `CinderFoundry.sol:44-47`.
