# Threat Model & Scenarios: upside-4-necromancer

## 6-Axis Classification

### Actor
- Actor: Learner EOA (`tx.origin`, later fixed as `challenger`)
  Privilege: challenge lifecycle identity root (`register`, `initialize`, `solve`, route checks).
  Evidence: `source/Challenge.sol:9-15`, `source/BaseChallenge.sol:21-43`, `source/NecromancerRoute.sol:20`
- Actor: Learner-controlled helper contract
  Privilege: practical executor of route-gated stages (EOA direct call is blocked).
  Evidence: `source/NecromancerRoute.sol:21`, `source/NecromancerVault.sol:44`, `source/NecromancerDesk.sol:65`
- Actor: System-derived display operator (unknown private key actor)
  Privilege: initial `_activeOperator` in desk.
  Evidence: `source/Necromancer.sol:37,75-83`, `source/NecromancerDesk.sol:49-51`
- Actor: Untrusted external contract/EOA (not learner origin)
  Privilege: can call unrestricted external functions.
  Evidence: `source/BaseChallenge.sol:21,26,40`, `source/Challenge.sol:9`

### Entity
- Entity: `Challenge`
  Role: user-facing register + solved query facade.
  Boundary: open external calls.
  Evidence: `source/Challenge.sol:6-19`
- Entity: `BaseChallenge`
  Role: learner state store and solve-bit transition.
  Boundary: learner identity inferred via `tx.origin`.
  Evidence: `source/BaseChallenge.sol:10-13,21-51`
- Entity: `Necromancer`
  Role: component deployment/orchestration and final verification.
  Boundary: internal `_verify` trusts `desk.closureNote`.
  Evidence: `source/Necromancer.sol:36-62`
- Entity: `NecromancerVault`
  Role: observation pipeline producing `observationDigest`.
  Boundary: route-gated contract-only caller.
  Evidence: `source/NecromancerVault.sol:44-93`
- Entity: `NecromancerPacked`
  Role: mid-value stage/commit pipeline producing `targetDigest`.
  Boundary: depends on Vault observed state.
  Evidence: `source/NecromancerPacked.sol:58-150`
- Entity: `NecromancerArchive`
  Role: survey/archive/rehydrate/sync pipeline.
  Boundary: depends on Vault/Packed states.
  Evidence: `source/NecromancerArchive.sol:82-179`
- Entity: `NecromancerDesk`
  Role: final closure pipeline and closure note issuer.
  Boundary: depends on Archive/Packed/Vault digests + operator checks.
  Evidence: `source/NecromancerDesk.sol:65-192`
- Entity: `NecromancerBundle` (supporting)
  Role: aggregate route hash helper.
  Boundary: read-only; not used by `_verify`.
  Evidence: `source/NecromancerBundle.sol:32-46`, `source/Necromancer.sol:58-62`

### Asset
- Asset: `solvedByLearner[learner]` and `Challenge.isSolved()` result.
  Impact if compromised: challenge completion/flag path.
  Evidence: `source/BaseChallenge.sol:11,45-50`, `source/Challenge.sol:17-19`
- Asset: `closureNote(learner)` non-zero property.
  Impact if compromised: direct `_verify` pass.
  Evidence: `source/Necromancer.sol:58-62`, `source/NecromancerDesk.sol:173-191`
- Asset: Desk operator integrity (`displayOperator`, `_activeOperator`, `bridgeActor`).
  Impact if compromised: unauthorized desk settlement.
  Evidence: `source/NecromancerDesk.sol:18-20,54-57,153-177`
- Asset: stage receipts/tickets/digests across components.
  Impact if compromised: state-machine bypass.
  Evidence: `source/NecromancerVault.sol:48-91`, `source/NecromancerPacked.sol:67-147`, `source/NecromancerArchive.sol:72-178`, `source/NecromancerDesk.sol:88-170`

### Flow
- Flow: `Challenge.register()` -> `registerLearner()` -> `initializeLearner()` -> `_init()` deploys `vault/packed/archive/desk`.
  Asset affected: learner registration/init + component addresses.
  Evidence: `source/Challenge.sol:9-15`, `source/BaseChallenge.sol:21-38`, `source/Necromancer.sol:36-56`
- Flow: Vault `observeRoot` + `observeLedger` -> `sealObservation`.
  Asset affected: `observed`, `observationDigest`.
  Evidence: `source/NecromancerVault.sol:44-93`
- Flow: Packed `stagePivot`/`commitPivot` + `stageTarget`/`commitTarget`.
  Asset affected: packed mid, `targetDigest`, `targetCommitted`.
  Evidence: `source/NecromancerPacked.sol:58-150`
- Flow: Archive `observeMarker`/`observePayload`/`sealSurvey` -> `archiveNode` -> `stageRehydrate` -> `rehydrateNode` -> `synchronize`.
  Asset affected: `rehydrateDigest`, `syncDigest`, `synchronized`.
  Evidence: `source/NecromancerArchive.sol:57-179`
- Flow: Desk `scanDesk` -> `bridgeDesk` -> `stageLane` -> `commitLane` -> `syncDesk` -> `settleDesk` -> `closureNote`.
  Asset affected: review/bridge/lane/sync/settled states and final note.
  Evidence: `source/NecromancerDesk.sol:65-192`
- Flow: `solve()` -> `_verify()` -> `closureNote(learner)`.
  Asset affected: final solved bit.
  Evidence: `source/BaseChallenge.sol:40-50`, `source/Necromancer.sol:58-62`

### Status
- Status: one-time challenger registration (`challenger == 0` required).
  Evidence: `source/Challenge.sol:10-12`
- Status: solving requires registered+initialized learner.
  Evidence: `source/BaseChallenge.sol:42-43`
- Status: each component enforces staged progression via `StageRequired`.
  Evidence: `source/NecromancerVault.sol:45,58,71`, `source/NecromancerPacked.sol:59-61,79-81,100-102,122-123`, `source/NecromancerArchive.sol:58,69,83,97,110-114,139,160`, `source/NecromancerDesk.sol:66,87,97-100,123-125,139,154`
- Status: closure requires strict postconditions (`bridgeActor` is contract, `displayOperator != bridgeActor`, `_activeOperator == bridgeActor`, `lastOrigin == expectedOrigin`).
  Evidence: `source/NecromancerDesk.sol:175-179`

### Control
- Control: `learnerRouteOnly` gate (route initialized, same `tx.origin`, contract caller only).
  Evidence: `source/NecromancerRoute.sol:18-23`
- Control: deterministic receipt/witness validation at each stage.
  Evidence: `source/NecromancerVault.sol:48-50,75-88`, `source/NecromancerPacked.sol:67-70,87-90,109-112,129-132`, `source/NecromancerArchive.sol:72-75,85-88,99-102,118-131,141-150,163-175`, `source/NecromancerDesk.sol:88-90,105-117,127-130,141-143,156-167`
- Control weakness candidate: assembly storage write in desk sync (`sstore(6, caller())`) bypasses typed assignment path.
  Evidence: `source/NecromancerDesk.sol:144-146`
- Control weakness candidate: identity/auth design couples privilege to `tx.origin`.
  Evidence: `source/BaseChallenge.sol:22,27,41`, `source/NecromancerRoute.sol:20`

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | `Challenge` | external | One-time challenger set, then self-calls register/init. |
| `isSolved()` | `Challenge` | external view | Final user-visible solved flag. |
| `registerLearner()` | `BaseChallenge` (inherited by `Challenge`) | external | Open call, learner=`tx.origin`. |
| `initializeLearner()` | `BaseChallenge` (inherited) | external | Requires registered learner. |
| `solve()` | `BaseChallenge` (inherited) | external | Calls `_verify`, updates solved bit. |
| `isRegistered(address)` | `BaseChallenge` (inherited) | external view | Registration status getter. |
| `isInitialized(address)` | `BaseChallenge` (inherited) | external view | Initialization status getter. |
| `isSolved(address)` | `BaseChallenge` (inherited) | external view | Per-learner solved getter. |
| `problemName()` | `Necromancer` | public pure | Constant problem name. |
| `problemHash()` | `Necromancer` | public pure | Constant precomputed hash. |
| `targetAddress()` | `Necromancer` | external view | Returns challenge contract address. |
| `components()` | `Necromancer` | external view | Returns learner component addresses for `tx.origin`. |
| `initialize(address,bytes32)` | `NecromancerVault` | external | Route init for vault instance. |
| `peek(bytes32)` | `NecromancerVault` | external view | Route-gated arbitrary storage read. |
| `observeRoot(bytes32)` | `NecromancerVault` | external | Vault stage 1. |
| `observeLedger(bytes32)` | `NecromancerVault` | external | Vault stage 2. |
| `sealObservation(bytes32)` | `NecromancerVault` | external | Vault stage 3 / finalize digest. |
| `initialize(address,bytes32,address)` | `NecromancerPacked` | external | Route init for packed instance. |
| `peek(bytes32)` | `NecromancerPacked` | external view | Route-gated arbitrary storage read. |
| `packedBoundaryDigest()` | `NecromancerPacked` | public view | Low/high boundary digest helper. |
| `targetReached()` | `NecromancerPacked` | public view | Checks mid reached expected target. |
| `stagePivot(bytes32)` | `NecromancerPacked` | external | Packed pivot staging. |
| `stageTarget(bytes32)` | `NecromancerPacked` | external | Packed target staging. |
| `commitPivot(uint64,uint64,bytes32)` | `NecromancerPacked` | external | Packed pivot commit. |
| `commitTarget(uint64,uint64,bytes32)` | `NecromancerPacked` | external | Packed target commit. |
| `initialize(address,bytes32,address,address)` | `NecromancerArchive` | external | Route init for archive instance. |
| `observeMarker(bytes32)` | `NecromancerArchive` | external | Archive survey marker stage. |
| `observePayload(bytes32,bytes32)` | `NecromancerArchive` | external | Archive survey payload stage. |
| `sealSurvey(bytes32)` | `NecromancerArchive` | external | Survey seal. |
| `archiveNode(bytes32)` | `NecromancerArchive` | external | Delete node, mark archived. |
| `stageRehydrate(uint256,bytes32)` | `NecromancerArchive` | external | Stage restore marker. |
| `rehydrateNode(bytes32)` | `NecromancerArchive` | external | Restore node marker. |
| `synchronize(bytes32)` | `NecromancerArchive` | external | Final archive sync. |
| `orphanPayload()` | `NecromancerArchive` | public view | Exposes payload at orphan key. |
| `nodeMarker()` | `NecromancerArchive` | public view | Exposes marker value. |
| `initialize(address,address,bytes32,address,address,address)` | `NecromancerDesk` | external | Route init for desk instance. |
| `peek(bytes32)` | `NecromancerDesk` | external view | Route-gated arbitrary storage read. |
| `scanDesk(bytes32)` | `NecromancerDesk` | external | Desk review stage. |
| `bridgeDesk(bytes32)` | `NecromancerDesk` | external | Desk bridge stage. |
| `stageLane(uint8,bytes32)` | `NecromancerDesk` | external | Desk lane staging. |
| `commitLane(bytes32)` | `NecromancerDesk` | external | Desk lane commit. |
| `syncDesk(bytes32)` | `NecromancerDesk` | external | Desk sync + assembly slot write. |
| `settleDesk(bytes32)` | `NecromancerDesk` | external | Final settle; `onlyActiveOperator`. |
| `closureNote(address)` | `NecromancerDesk` | external view | Final verification note. |
| `components()` | `NecromancerBundle` | external view | Returns bundle addresses. |
| `routeAnchor(address)` | `NecromancerBundle` | external view | Aggregate route trace note. |

## Scenario Candidates

### S-01 (Pattern 01: Actor -> Entity -> Asset)
Due to fixed-slot assembly mutation in `syncDesk`, unauthorized learner helper contract can act on desk operator state via `syncDesk(bytes32)` and impact `closureNote`/solve asset.
- EntryPoint: `NecromancerDesk.syncDesk(bytes32)`
- Evidence: `source/NecromancerDesk.sol:138-151` (especially `144-146`)
- Status: Unverified

### S-02 (Pattern 02: Actor Privilege Separation Violation)
Due to operator integrity weakness, low-privilege bridge actor can perform action intended for active operator via `syncDesk(bytes32)` then `settleDesk(bytes32)` and impact final settlement asset.
- EntryPoint: `NecromancerDesk.syncDesk(bytes32)` -> `NecromancerDesk.settleDesk(bytes32)`
- Evidence: `source/NecromancerDesk.sol:54-57,144-146,153-171`
- Status: Unverified

### S-03 (Pattern 03: Forced Control Between Entities)
Due to Desk trusting Archive/Packed outputs as authoritative preconditions, attacker can force Desk state progression by manipulating Archive/Packed transition chain via their public route-gated entrypoints and impact closure asset.
- EntryPoint: `NecromancerArchive.stageRehydrate(...)` / `rehydrateNode(...)` / `synchronize(...)` -> `NecromancerDesk.stageLane(...)` / `commitLane(...)`
- Evidence: `source/NecromancerDesk.sol:97-100,122-129`, `source/NecromancerArchive.sol:109-179`, `source/NecromancerPacked.sol:121-150`
- Status: Unverified

### S-04 (Pattern 04: Control / Status Conflict)
Due to identity control using `tx.origin` while execution requires contract caller, attacker can manipulate stage/status transitions through an intermediary contract despite intent to tightly bind authority to learner.
- EntryPoint: any `learnerRouteOnly` stage, e.g. `NecromancerVault.observeRoot(bytes32)`
- Evidence: `source/NecromancerRoute.sol:20-21`, `source/NecromancerVault.sol:44-55`
- Status: Unverified

### S-05 (Pattern 05: Trust Boundary Crossing)
Due to lifecycle functions accepting untrusted callers and deriving learner from `tx.origin`, attacker-controlled contracts can cross boundary and trigger register/init/solve for victim-origin sessions.
- EntryPoint: `Challenge.register()`, `BaseChallenge.solve()`
- Evidence: `source/Challenge.sol:9-15`, `source/BaseChallenge.sol:21-43`
- Status: Unverified

## Quarantine

### Q-01 — `NecromancerClones` based clone-confusion hypothesis
Issue: minimal-proxy creation utility could enable implementation/instance confusion in other systems.
Reason for quarantine: no reachable entrypoint in this challenge invokes `NecromancerClones.clone`.
Evidence: `source/NecromancerClones.sol:4-21`
Revisit if: later harness/script introduces runtime call path to this library.
