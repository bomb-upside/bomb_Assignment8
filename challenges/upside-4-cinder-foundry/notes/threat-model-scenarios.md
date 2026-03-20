# Threat Model & Scenarios: upside-4-cinder-foundry

## 6-Axis Classification

### Actor
- Actor: First caller EOA (`challenger`)
  - Privilege: First `register()` caller is permanently recorded as `challenger`; solve state is evaluated for that learner only.
  - Evidence: `Challenge.sol:9-11`, `Challenge.sol:17-18`.
- Actor: Learner-origin EOA (`tx.origin` identity)
  - Privilege: Registration/initialization/solve identity is always `tx.origin` in base layer.
  - Evidence: `BaseChallenge.sol:21-23`, `BaseChallenge.sol:27-28`, `BaseChallenge.sol:41-42`.
- Actor: Attacker-controlled contract operator
  - Privilege: Required shape for route progression functions; first valid contract caller becomes `operator` and is enforced thereafter.
  - Evidence: `CinderRoute.sol:21-28`.
- Actor: Factory stack (`CinderFactory` and forge helpers)
  - Privilege: Deploys all learner modules and wires peers during `_init`.
  - Evidence: `CinderFoundry.sol:35-41`, `CinderFactory.sol:25-35`, `CinderForgeHelper.sol:8-23`.

### Entity
- Entity: `Challenge`
  - Role: User-facing harness with one-shot challenger registration.
  - Boundary: `register()` can be called once globally.
  - Evidence: `Challenge.sol:9-15`.
- Entity: `BaseChallenge`
  - Role: Generic learner lifecycle and solve state storage.
  - Boundary: Publicly callable lifecycle functions; identity tied to `tx.origin`.
  - Evidence: `BaseChallenge.sol:21-50`.
- Entity: `CinderFoundry`
  - Role: Challenge-specific initializer and verifier.
  - Boundary: Trusts learner module addresses from `factory.deploy` and bundle verification output.
  - Evidence: `CinderFoundry.sol:35-48`.
- Entity: `CinderEnvelope`
  - Role: Artifact deployment and probe-based echo capture.
  - Boundary: Route-gated; depends on Program/Reservation state for later steps.
  - Evidence: `CinderEnvelope.sol:56-180`.
- Entity: `CinderProgram`
  - Role: Runtime deployment, runtime shape filtering, and probe-based checks.
  - Boundary: Route-gated; cross-checks Envelope/Reservation progress.
  - Evidence: `CinderProgram.sol:58-173`, `CinderProgram.sol:175-205`.
- Entity: `CinderReservation`
  - Role: CREATE2 prediction/deploy path and runtime probe checks.
  - Boundary: Route-gated; cross-checks Envelope/Program progress.
  - Evidence: `CinderReservation.sol:61-199`.
- Entity: `CinderBundle`
  - Role: Read-only aggregation of all route predicates into final `routeAnchor`.
  - Boundary: Consumes module state via interfaces.
  - Evidence: `CinderBundle.sol:23-54`, `CinderBundle.sol:76-200`.

### Asset
- Asset: `solvedByLearner[challenger]`
  - Impact: Directly determines challenge-local success.
  - Evidence: `Challenge.sol:17-18`, `BaseChallenge.sol:45-50`.
- Asset: Learner component address mappings (`envelopeByLearner`, `programByLearner`, `reservationByLearner`, `bundleByLearner`)
  - Impact: Required substrate for verification.
  - Evidence: `CinderFoundry.sol:14-18`, `CinderFoundry.sol:35-41`, `CinderFoundry.sol:50-54`.
- Asset: Bundle anchors (`entryAnchor`, `participantAnchor`, `envelopeAnchor`, `programAnchor`, `reservationAnchor`, `couplingAnchor`)
  - Impact: Any zero anchor fails solve verification.
  - Evidence: `CinderBundle.sol:25-42`.
- Asset: Route progression state in each module (`surveyNote`, `stateAnchor`, `review/observe/prediction anchors`, `echoes`, `settled` flags)
  - Impact: Feeds directly into bundle checks.
  - Evidence: `CinderEnvelope.sol:21-33`, `CinderProgram.sol:22-35`, `CinderReservation.sol:21-37`, `CinderBundle.sol:76-199`.

### Flow
- Flow: `register()` -> `registerLearner()` -> `initializeLearner()` -> `_init()` -> `factory.deploy()`
  - Effect: Learner-specific module triplet + bundle are created and stored.
  - Evidence: `Challenge.sol:13-15`, `BaseChallenge.sol:26-35`, `CinderFoundry.sol:35-41`, `CinderFactory.sol:21-41`.
- Flow: Route gating and operator latching
  - Effect: Meaningful module entrypoints require learner-origin transaction via contract caller; first contract caller is latched as `operator`.
  - Evidence: `CinderRoute.sol:16-28`.
- Flow: Envelope progression
  - Effect: Survey/stage/deploy/review/probe pipeline sets `deployedArtifact`, echoes, and `settled`.
  - Evidence: `CinderEnvelope.sol:47-180`.
- Flow: Program progression
  - Effect: Survey/stage/deploy/observe/probe pipeline sets runtime state, observed mask, echoes, and `settled`.
  - Evidence: `CinderProgram.sol:49-173`.
- Flow: Reservation progression
  - Effect: CREATE2 prediction/deploy/review pipeline sets deployed runtime alignment, echoes, and `settled`.
  - Evidence: `CinderReservation.sol:52-199`.
- Flow: `solve()` -> `_verify()` -> `routeAnchor(learner)`
  - Effect: Learner marked solved if all aggregate predicates pass.
  - Evidence: `BaseChallenge.sol:40-50`, `CinderFoundry.sol:43-48`, `CinderBundle.sol:23-54`.

### Status
- Status: Single global challenger slot
  - Rule: `register()` requires `challenger == address(0)`.
  - Evidence: `Challenge.sol:10`.
- Status: Lifecycle gating in base layer
  - Rule: Must be registered before initialize/solve; must be initialized before solve.
  - Evidence: `BaseChallenge.sol:28-29`, `BaseChallenge.sol:42-43`.
- Status: Operator immutability after first bind
  - Rule: First valid contract caller becomes `operator`; any different caller reverts.
  - Evidence: `CinderRoute.sol:23-28`.
- Status: Strict route ordering
  - Rule: Each module enforces staged state transitions (`survey` first, then stage/deploy/review/finalize).
  - Evidence: `CinderEnvelope.sol:58-59`, `76-79`, `98-99`, `155-158`; `CinderProgram.sol:60-61`, `80-83`, `103-104`, `147-150`; `CinderReservation.sol:69-73`, `98-99`, `113-116`, `173-176`.
- Status: Program runtime bytecode policy
  - Rule: runtime must match staged hash, satisfy size bound, and pass opcode whitelist.
  - Evidence: `CinderProgram.sol:81-83`, `175-205`.

### Control
- Control: `tx.origin`-based identity
  - Weakness: Identity and operational caller are intentionally split (`tx.origin` learner + contract `msg.sender` operator), which broadens composability for attacker contracts.
  - Evidence: `BaseChallenge.sol:21-23`, `41-42`; `CinderRoute.sol:16-28`.
- Control: Route gate requires contract sender
  - Weakness: Meant as restriction, but it implicitly mandates a programmable caller, enabling deterministic automation of memo/ticket sequences.
  - Evidence: `CinderRoute.sol:22-23`.
- Control: Hash-based memo/ticket/receipt checks
  - Weakness: Strong consistency checks, but no off-chain signature/auth source; values are recomputable from public state and controlled parameters.
  - Evidence: `CinderEnvelope.sol:61-69`, `81-83`; `CinderProgram.sol:63-71`, `84-87`; `CinderReservation.sol:74-87`, `117-119`.
- Control: Public `bindPeers()`
  - Weakness: No caller authorization; safety depends on one-time write and immediate factory binding.
  - Evidence: `CinderEnvelope.sol:41-45`, `CinderProgram.sol:43-47`, `CinderReservation.sol:46-50`, `CinderFactory.sol:30-33`.

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | `Challenge` | `external` | One-shot challenger registration; auto-register + auto-init |
| `registerLearner()` | `BaseChallenge` | `external` | Public learner registration keyed by `tx.origin` |
| `initializeLearner()` | `BaseChallenge` | `external` | Public learner init; deploys module set once per learner |
| `solve()` | `BaseChallenge` | `external` | Public verify-and-mark-solved path |
| `targetAddress()` | `CinderFoundry` | `external view` | Discovery helper |
| `components()` | `CinderBundle` | `external view` | Returns component addresses |
| `routeAnchor(address)` | `CinderBundle` | `external view` | Final aggregate verifier anchor |
| `deploy(address,bytes32)` | `CinderFactory` | `external` | Deploys and binds all core modules |
| `create(address,bytes32)` | `CinderEnvelopeForge` | `external` | Raw module deploy helper |
| `create(address,bytes32)` | `CinderProgramForge` | `external` | Raw module deploy helper |
| `create(address,bytes32)` | `CinderReservationForge` | `external` | Raw module deploy helper |
| `bindPeers(address,address)` | `CinderEnvelope` | `external` | One-time peer wiring; no caller auth |
| `surveyArtifact(bytes32)` | `CinderEnvelope` | `external` | Starts envelope route |
| `stageCreation(bytes32,bytes32,bytes32)` | `CinderEnvelope` | `external` | Stages artifact creation hash |
| `deployArtifact(bytes,bytes32)` | `CinderEnvelope` | `external` | Deploys artifact via `create` |
| `armReview(bytes32,bytes32)` | `CinderEnvelope` | `external` | Starts review anchor stage |
| `samplePrimary(bytes32)` | `CinderEnvelope` | `external` | First probe sample |
| `sampleMirror(bytes32)` | `CinderEnvelope` | `external` | Second probe sample |
| `consolidateEnvelope(bytes32)` | `CinderEnvelope` | `external` | Final envelope settle |
| `bindPeers(address,address)` | `CinderProgram` | `external` | One-time peer wiring; no caller auth |
| `surveyProgram(bytes32)` | `CinderProgram` | `external` | Starts program route |
| `stageRuntime(bytes32,bytes32,bytes32)` | `CinderProgram` | `external` | Stages runtime hash |
| `deployRuntime(bytes,bytes32)` | `CinderProgram` | `external` | Deploys runtime after whitelist scan |
| `openObservation(bytes32,bytes32)` | `CinderProgram` | `external` | Opens observation phase |
| `captureMirror(bytes32)` | `CinderProgram` | `external` | Captures mirror probe |
| `finalizeProgram(bytes32)` | `CinderProgram` | `external` | Final program settle |
| `bindPeers(address,address)` | `CinderReservation` | `external` | One-time peer wiring; no caller auth |
| `surveyManifest(bytes32)` | `CinderReservation` | `external` | Starts reservation route |
| `stageReservation(bytes32,address,bytes32,bytes32,bytes32)` | `CinderReservation` | `external` | Stages CREATE2 prediction data |
| `confirmPrediction(bytes32)` | `CinderReservation` | `external` | Verifies computed CREATE2 address |
| `deployReserved(bytes,bytes32)` | `CinderReservation` | `external` | Deploys reserved runtime via `create2` |
| `reviewPrimary(bytes32)` | `CinderReservation` | `external` | First reservation probe |
| `reviewMirror(bytes32)` | `CinderReservation` | `external` | Mirror reservation probe |
| `finalizeReservation(bytes32)` | `CinderReservation` | `external` | Final reservation settle |

## Scenario Candidates

### S-01
> Due to public solve flow and verification depending only on learner-module state convergence, an attacker-controlled contract can act on Envelope/Program/Reservation via their route entrypoints and impact `solvedByLearner[challenger]` via `solve()`.

- EntryPoint: `Challenge.register()`, module route functions, `BaseChallenge.solve()`
- Pattern: 01 Actor -> Entity -> Asset
- Status: Unverified
- Evidence:
  - Public solve marks success when `_verify()` passes: `BaseChallenge.sol:40-50`.
  - `_verify()` depends on nonzero `routeAnchor`: `CinderFoundry.sol:43-48`.
  - `routeAnchor` is built from module states only: `CinderBundle.sol:23-54`, `76-200`.

### S-02
> Due to learner identity being bound to `tx.origin` while operation authority is bound to a contract `msg.sender`, an unauthorized operator contract under the same origin can perform learner-reserved route actions via `survey*` and subsequent progression functions and impact final solve state.

- EntryPoint: `CinderEnvelope.surveyArtifact()`, `CinderProgram.surveyProgram()`, `CinderReservation.surveyManifest()`
- Pattern: 02 Actor privilege separation violation
- Status: Unverified
- Evidence:
  - Learner identity is `tx.origin`: `BaseChallenge.sol:21-23`, `41-42`.
  - Route gate requires contract sender and latches operator: `CinderRoute.sol:16-28`.

### S-03
> Due to `CinderFoundry` trusting `CinderBundle.routeAnchor()` as the sole final predicate, an attacker can force control from module entities into bundle verification by manipulating interdependent module states through public route entrypoints and impact solve status.

- EntryPoint: `BaseChallenge.solve()` after module entrypoint sequence
- Pattern: 03 Forced control between entities
- Status: Unverified
- Evidence:
  - Trust edge: `_verify()` delegates to bundle anchor output: `CinderFoundry.sol:43-48`.
  - Bundle uses cross-entity coupling checks from interfaces: `CinderBundle.sol:161-200`.

### S-04
> Due to strict but chainable status transitions, an attacker can bypass intended “difficulty” control by deterministically precomputing all memo/ticket/receipt values and driving status from unset to settled through route entrypoints, impacting verification anchors.

- EntryPoint: `stageCreation`, `deployArtifact`, `openObservation`, `confirmPrediction`, `finalize*` functions
- Pattern: 04 Control / Status conflict
- Status: Unverified
- Evidence:
  - Each route step is guarded mainly by deterministic hash equality checks and status flags: `CinderEnvelope.sol:56-180`, `CinderProgram.sol:58-173`, `CinderReservation.sol:61-199`.

### S-05
> Due to trust-boundary crossing through attacker-supplied runtime/artifact code executed via `staticcall` probes, an attacker-controlled contract can inject behavior into module probe checks via `deployArtifact`, `deployRuntime`, and `deployReserved`, and impact verifier-facing echoes/anchors.

- EntryPoint: `CinderEnvelope.deployArtifact()`, `CinderProgram.deployRuntime()`, `CinderReservation.deployReserved()`
- Pattern: 05 Trust Boundary crossing
- Status: Unverified
- Evidence:
  - Modules deploy attacker-provided code via `create`/`create2`: `CinderEnvelope.sol:76-87`, `CinderProgram.sol:78-93`, `CinderReservation.sol:111-124`.
  - Probe values are consumed from `staticcall` to deployed addresses: `CinderEnvelope.sol:188-191`, `CinderProgram.sol:227-230`, `CinderReservation.sol:212-215`.

## Quarantine

### Q-01 — Pre-binding takeover through public `bindPeers()`
Issue: `bindPeers()` has no caller authorization on all three modules.
Reason for quarantine: No practical attacker EntryPoint was found before factory wiring, because `CinderFactory.deploy()` creates modules and calls all `bindPeers()` in the same transaction before user interaction.
Revisit if: dynamic analysis uncovers a reordering or alternate deployment path where module instances are exposed before factory binding.

## Overall Phase 1 Assessment
- The battleground is state orchestration across three route modules under a `tx.origin` + contract-operator split.
- The likely exploit surface is not value extraction but satisfying verifier predicates with attacker-controlled deployed bytecode and deterministic hash choreography.
