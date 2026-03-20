# Threat Model and Scenario Candidates — upside-4-necromancer

## Scope Note
- Requested `challenges/upside-4-necromancer/source/` is missing in current workspace.
- Evidence below is grounded in `challenges/upside-4-necromancer-codex/source/*`.

## 6-Axis Classification

### Actor
- Actor: Learner EOA (`tx.origin`)
  Privilege: register/initialize/solve subject, must match route owner.
  Evidence: `BaseChallenge.sol:22-23,27-28,41-43`, `NecromancerRoute.sol:20`
- Actor: Attacker-controlled helper contract (bridge/stager contract)
  Privilege: required caller for route-gated stage functions (`msg.sender` must be contract).
  Evidence: `NecromancerRoute.sol:21-22`
- Actor: First registrant (global challenge claimant)
  Privilege: permanently sets `challenger` once.
  Evidence: `Challenge.sol:9-12`
- Actor: Derived display operator address
  Privilege: enforced by `onlyActiveOperator` in `settleDesk` via `_activeOperator` initialization.
  Evidence: `Necromancer.sol:37-50`, `NecromancerDesk.sol:50,54-56,153`

### Entity
- Entity: `Challenge`
  Role: top-level solved-state gate and one-time challenge claimant.
  Boundary: open `register()`, first-call only.
  Evidence: `Challenge.sol:9-19`
- Entity: `BaseChallenge`
  Role: lifecycle coordinator keyed by learner.
  Boundary: no role modifier; state keyed by `tx.origin`.
  Evidence: `BaseChallenge.sol:21-51`
- Entity: `Necromancer`
  Role: deploys 4 component contracts per learner and verifies via desk closure.
  Boundary: internal verification trust on component state.
  Evidence: `Necromancer.sol:36-62`
- Entity: `NecromancerVault`
  Role: initial observation digests (`observationDigest`) for downstream stages.
  Boundary: route-gated external calls.
  Evidence: `NecromancerVault.sol:44-93`
- Entity: `NecromancerPacked`
  Role: packed mid-field transitions (`pivot` -> `target`) anchored to vault digest.
  Boundary: route-gated + state-machine checks.
  Evidence: `NecromancerPacked.sol:58-150`
- Entity: `NecromancerArchive`
  Role: survey/archive/rehydrate/sync state machine producing `syncDigest`.
  Boundary: route-gated + dependency checks on vault/packed.
  Evidence: `NecromancerArchive.sol:82-179`
- Entity: `NecromancerDesk`
  Role: final closure pipeline; sole verifier dependency.
  Boundary: route-gated, operator check, closure consistency checks.
  Evidence: `NecromancerDesk.sol:65-192`

### Asset
- Asset: `solvedByLearner[challenger] == true`
  Impact: official challenge completion.
  Evidence: `Challenge.sol:17-19`, `BaseChallenge.sol:45-50`
- Asset: `closureNote(learner) != 0`
  Impact: direct `_verify` pass condition.
  Evidence: `Necromancer.sol:58-62`, `NecromancerDesk.sol:173-192`
- Asset: Integrity of route ownership (`learner` binding, origin continuity)
  Impact: prevents cross-user stage hijack.
  Evidence: `NecromancerRoute.sol:9,18-23`, `Desk.sol:178`
- Asset: Operator control state (`displayOperator`, `_activeOperator`, `bridgeActor`)
  Impact: controls ability to finalize desk settlement.
  Evidence: `Desk.sol:18-20,54-56,148,153,176-177`

### Flow
- Flow: `Challenge.register()` -> `registerLearner()` -> `initializeLearner()` -> `_init()` -> deploy+initialize 4 components.
  Asset affected: learner registration/init state and component topology.
  Evidence: `Challenge.sol:9-15`, `BaseChallenge.sol:21-38`, `Necromancer.sol:36-56`
- Flow: Vault observation path (`observeRoot`, `observeLedger`, `sealObservation`) produces `observationDigest`.
  Asset affected: downstream digest prerequisites.
  Evidence: `NecromancerVault.sol:44-93`
- Flow: Packed path (`stagePivot`, `commitPivot`, `stageTarget`, `commitTarget`) produces `targetDigest` and `targetCommitted`.
  Asset affected: packed target reachability.
  Evidence: `NecromancerPacked.sol:58-150`
- Flow: Archive path (`observe*`, `sealSurvey`, `archiveNode`, `stageRehydrate`, `rehydrateNode`, `synchronize`) produces `syncDigest`.
  Asset affected: archive lifecycle completion.
  Evidence: `NecromancerArchive.sol:57-179`
- Flow: Desk path (`scanDesk`, `bridgeDesk`, `stageLane`, `commitLane`, `syncDesk`, `settleDesk`) ends in `closureNote`.
  Asset affected: final verification output.
  Evidence: `NecromancerDesk.sol:65-192`
- Flow: `solve()` checks `_verify()` -> reads `closureNote(learner)`.
  Asset affected: `solvedByLearner` flag.
  Evidence: `BaseChallenge.sol:40-50`, `Necromancer.sol:58-62`

### Status
- Status: One-time global challenger assignment.
  Risk: first-caller monopoly/DoS for shared instance.
  Evidence: `Challenge.sol:9-12`
- Status: Learner must be both registered and initialized before `solve()`.
  Evidence: `BaseChallenge.sol:42-44`
- Status: Every component enforces strict staged progression via booleans/tickets.
  Evidence: `Vault.sol:45,58,71`, `Packed.sol:59-61,79-81,100-102,122-123`, `Archive.sol:83,97,110-114,139-140,160`, `Desk.sol:66-67,86-87,97-100,123-125,139,154`
- Status: Desk closure additionally requires specific actor relationship invariants.
  Evidence: `Desk.sol:174-179`

### Control
- Control: Route guard requires initialized route, matching learner origin, and contract caller.
  Evidence: `NecromancerRoute.sol:18-23`
- Control: Digest-based witness validation for most mutating actions.
  Evidence: `Vault.sol:48-50,75-88`, `Packed.sol:67-69,87-89,109-111,129-131`, `Archive.sol:72-75,85-88,99-101,118-131`, `Desk.sol:88-90,105-117,127-130,141-143,156-167`
- Control: Operator restriction on final settlement.
  Evidence: `Desk.sol:54-57,153`
- Control Weakness Candidate: raw storage write in `syncDesk` (`sstore(6, caller())`) without symbolic variable assignment.
  Evidence: `Desk.sol:144-146`
- Control Weakness Candidate: `tx.origin` trust anchor across auth logic.
  Evidence: `BaseChallenge.sol:22,27,41`, `NecromancerRoute.sol:20`

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | `Challenge` | external | One-time challenger set + self-calls register/init |
| `isSolved()` | `Challenge` | external view | Final solve signal for platform |
| `registerLearner()` | `BaseChallenge` | external | Learner keyed by `tx.origin` |
| `initializeLearner()` | `BaseChallenge` | external | Generates seed and deploy-init chain |
| `solve()` | `BaseChallenge` | external | Sets `solvedByLearner` when `_verify` passes |
| `isRegistered(address)` | `BaseChallenge` | external view | Registration status getter |
| `isInitialized(address)` | `BaseChallenge` | external view | Init status getter |
| `isSolved(address)` | `BaseChallenge` | external view | Per-learner solved getter |
| `targetAddress()` | `Necromancer` | external view | Returns challenge contract address |
| `components()` | `Necromancer` | external view | Returns components for `tx.origin` |
| `initialize(...)` | `Vault/Packed/Archive/Desk` | external | First-call init guarded by `_initializeRoute` |
| `peek(bytes32)` | `Vault/Packed/Desk` | external view | Raw storage read with route guard |
| `observeRoot/observeLedger/sealObservation` | `Vault` | external | Produces `observationDigest` |
| `packedBoundaryDigest()` | `Packed` | public view | Boundary hash used in witness checks |
| `targetReached()` | `Packed` | public view | `targetCommitted && mid == expectedTargetMid` |
| `stagePivot/stageTarget/commitPivot/commitTarget` | `Packed` | external | Mid transition pipeline |
| `observeMarker/observePayload/sealSurvey/archiveNode/stageRehydrate/rehydrateNode/synchronize` | `Archive` | external | Archive lifecycle pipeline |
| `orphanPayload()/nodeMarker()` | `Archive` | public view | Exposes node state |
| `scanDesk/bridgeDesk/stageLane/commitLane/syncDesk/settleDesk` | `Desk` | external | Final closure pipeline |
| `closureNote(address)` | `Desk` | external view | Sole verifier predicate input |
| `components()/routeAnchor(address)` | `Bundle` | external view | Aggregate read-only completion proofs |

## Scenario Candidates

### S-01 (Pattern 01: Actor -> Entity -> Asset)
Due to deterministic digest checks built from readable on-chain state and caller identity, an attacker-controlled helper contract can act on Vault/Packed/Archive/Desk via `observeRoot`/`stagePivot`/`stageRehydrate`/`syncDesk` entrypoints and impact the `closureNote` asset used by `_verify`.

EntryPoints: `NecromancerVault.observeRoot`, `NecromancerPacked.stagePivot`, `NecromancerArchive.stageRehydrate`, `NecromancerDesk.syncDesk`.
Evidence: `Vault.sol:47-50`, `Packed.sol:67-69`, `Archive.sol:118-131`, `Desk.sol:141-149`.

### S-02 (Pattern 02: Privilege Separation Violation)
Due to one-time global claimant lock without role separation, an unauthorized early actor can act on challenge ownership via `Challenge.register()` and impact another learner's ability to become the official `challenger`.

EntryPoint: `Challenge.register`.
Evidence: `Challenge.sol:9-12`.

### S-03 (Pattern 03: Forced Control Between Entities)
Due to Desk trusting Archive/Packed digest outputs as hard prerequisites, an attacker can act on `NecromancerArchive` and `NecromancerPacked` via `stageRehydrate` and `commitTarget` to force Desk lane/settlement state transitions and impact final closure generation.

EntryPoints: `NecromancerArchive.stageRehydrate`, `NecromancerPacked.commitTarget`, followed by `NecromancerDesk.stageLane`.
Evidence: `Archive.sol:110-123`, `Packed.sol:133-146`, `Desk.sol:97-110`.

### S-04 (Pattern 04: Control / Status Conflict)
Due to potential control-state mismatch from raw slot write in `syncDesk`, an unauthorized actor can act on operator-related state via `NecromancerDesk.syncDesk` and impact the `displayOperator/_activeOperator/bridgeActor` invariants required by `closureNote`.

EntryPoint: `NecromancerDesk.syncDesk`.
Evidence: `Desk.sol:144-149`, `Desk.sol:176-177`.

### S-05 (Pattern 05: Trust Boundary Crossing)
Due to route authorization depending on `tx.origin` plus any contract caller, an attacker-controlled contract can cross from untrusted execution context into trusted learner route via all `learnerRouteOnly` entrypoints and impact staged state assets (`observed`, `targetCommitted`, `synchronized`, `settled`).

EntryPoints: all `learnerRouteOnly` functions (e.g., `observeRoot`, `stagePivot`, `synchronize`, `settleDesk`).
Evidence: `NecromancerRoute.sol:18-23`.

## Quarantine

### Q-01 — Direct EOA completion path
Issue: Attempting to complete pipeline with only EOA calls.
Reason for quarantine: No reachable entrypoint because `learnerRouteOnly` rejects `msg.sender == tx.origin` and EOAs (`code.length == 0`).
Revisit if: an alternate non-route path to mutate required stage flags is discovered.
Evidence: `NecromancerRoute.sol:21`.

### Q-02 — Arbitrary takeover of `_activeOperator`
Issue: Final `settleDesk` requires `msg.sender == _activeOperator`.
Reason for quarantine: No explicit setter entrypoint for `_activeOperator` after `initialize`; feasibility depends on indirect storage-corruption path not yet proven.
Revisit if: static analysis confirms a write primitive reaching Desk slot of `_activeOperator`.
Evidence: `Desk.sol:50,54-57,153`.
