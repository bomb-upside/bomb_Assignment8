# Threat Model & Scenarios: upside-4-rollapp-sequencer

## 6-Axis Classification

### Actor
- Actor: Challenger EOA (`challenger`)
  - Privilege: the only identity that can satisfy `_activeManifestLearner()` and final solve checks.
  - Evidence: `ChallengeApp.sol:221-222`, `ChallengeApp.sol:583-587`, `ChallengeApp.sol:461-463`.
- Actor: Arbitrary external EOA (pre-register or non-challenger)
  - Privilege: can call most external/public functions, but is blocked by stage guards.
  - Evidence: external functions in `ChallengeApp.sol:95-205`; guard checks in `ChallengeApp.sol:585-587`, `ChallengeApp.sol:461-468`.
- Actor: RollApp contract (`rollApp_`)
  - Privilege: exclusive caller for stage callback functions.
  - Evidence: `ChallengeApp.sol:177-205`, `ChallengeApp.sol:228-233`.
- Actor: Sequencer owner (deployer = ChallengeApp)
  - Privilege: can set commitments/root/rollApp in sequencer.
  - Evidence: `Sequencer.sol:23-26`, `Sequencer.sol:72-99`, `Sequencer.sol:131-136`.
- Actor: Authorized writers in StateStorage (owner, RollApp, Sequencer)
  - Privilege: can mutate nonce/commitments/root.
  - Evidence: `StateStorage.sol:76-83`, setter functions at `StateStorage.sol:60-74`.

### Entity
- Entity: `ChallengeApp`
  - Role: orchestrator + verifier + puzzle state machine.
  - Boundary: registration is EOA-only one-shot; stage callbacks are rollApp-only.
  - Evidence: `ChallengeApp.sol:61-64`, `ChallengeApp.sol:215-226`, `ChallengeApp.sol:228-233`.
- Entity: `RollApp`
  - Role: accepts/validates/finalizes state and executes routed calldata to destination.
  - Boundary: no owner modifier; behavior scoped by `tx.origin` mappings.
  - Evidence: `RollApp.sol:12-14`, `RollApp.sol:32-95`, `RollApp.sol:57-58`.
- Entity: `Sequencer`
  - Role: validates state schema and computes commitment format.
  - Boundary: admin setters only owner; validation uses `tx.origin` submitter identity.
  - Evidence: `Sequencer.sol:54-70`, `Sequencer.sol:72-99`, `Sequencer.sol:131-136`.
- Entity: `StateStorage`
  - Role: stores per-origin commitment root and nonce.
  - Boundary: writers are restricted; storage keys use `tx.origin`.
  - Evidence: `StateStorage.sol:19-22`, `StateStorage.sol:45-74`, `StateStorage.sol:76-83`.

### Asset
- Asset: solve bit `_rollAppStatesReceived[challenger]`.
  - Impact: directly controls challenge completion.
  - Evidence: `ChallengeApp.sol:41`, `ChallengeApp.sol:211-213`, `ChallengeApp.sol:473-475`.
- Asset: stage integrity (`_rollAppStageMask`, `_rollAppStageDigest`).
  - Impact: unauthorized progression breaks puzzle trust.
  - Evidence: `ChallengeApp.sol:42-43`, `ChallengeApp.sol:460-473`.
- Asset: manifest/window integrity (`_routeManifestMask`, `_routeManifestAnchor`, `_routeWindowStageDigest`, `_routeWindowAnchor`).
  - Impact: gating controls route-stage acceptance.
  - Evidence: `ChallengeApp.sol:44-47`, `ChallengeApp.sol:149-175`, `ChallengeApp.sol:597-607`.
- Asset: per-user state commitments/root/nonce in StateStorage.
  - Impact: affects proof validation and accepted state updates.
  - Evidence: `StateStorage.sol:19-22`, `StateStorage.sol:45-74`; read in `RollApp.sol:86`.

### Flow
- Flow: `register()` -> `_seedChallengeState()` -> sequencer sets commitments/root.
  - Data/control: creates 5 routed states and commits leaf root.
  - Evidence: `ChallengeApp.sol:215-226`, `ChallengeApp.sol:355-369`.
- Flow: Manifest sequence (5 calls) then route-window (2 calls).
  - Data/control: advances masks and anchors in strict order.
  - Evidence: `ChallengeApp.sol:95-175`, `ChallengeApp.sol:590-607`.
- Flow: `RollApp.updateState()` -> `_verifyProof()` -> `stateFinalized[tx.origin][stateHash] = state`.
  - Data/control: validates proof against `stateStorage.getMerkleProofRoot()`.
  - Evidence: `RollApp.sol:65-95`.
- Flow: `RollApp.execState(stateHash)` -> `sequencer.formatData()` -> low-level call to `_dst`.
  - Data/control: executes decoded calldata on destination contract.
  - Evidence: `RollApp.sol:47-63`.
- Flow: Challenge callback `prime/cache/arm/reveal/recvRollAppData` -> `_applyRouteStage()`.
  - Data/control: final stage writes solved bit when FULL mask reached.
  - Evidence: `ChallengeApp.sol:177-205`, `ChallengeApp.sol:460-476`.

### Status
- Status: `initialized` starts false and flips once in `register()`.
  - Constraint: `register` reverts if already initialized.
  - Evidence: `ChallengeApp.sol:34`, `ChallengeApp.sol:61-64`, `ChallengeApp.sol:220`.
- Status: challenger identity fixed at register time.
  - Constraint: many flows require `tx.origin == challenger`.
  - Evidence: `ChallengeApp.sol:221-222`, `ChallengeApp.sol:583-587`.
- Status: stage masks must progress through required exact sequence.
  - Constraint: each stage has exact `requiredMask` and digest expectations.
  - Evidence: `ChallengeApp.sol:401-458`, `ChallengeApp.sol:460-468`.
- Status: manifest must be fully sealed and route window anchored before stage callbacks are accepted.
  - Evidence: `ChallengeApp.sol:464-467`, `ChallengeApp.sol:639-657`, `ChallengeApp.sol:809-821`.
- Status: StateStorage init gate is non-standard (owner can reinitialize even when initialized).
  - Evidence: `StateStorage.sol:35-42`.

### Control
- Control: `onlyRollApp` restricts stage callback entrypoints.
  - Evidence: `ChallengeApp.sol:228-233`, applied at `ChallengeApp.sol:177-205`.
- Control: EOA-only register (`msg.sender == tx.origin`).
  - Evidence: `ChallengeApp.sol:215-218`.
- Control: sequencer admin functions are owner-only.
  - Evidence: `Sequencer.sol:72-99`, `Sequencer.sol:131-136`.
- Control: StateStorage writes gated by `onlyAuthorized`.
  - Evidence: `StateStorage.sol:60-74`, `StateStorage.sol:76-83`.
- Control Weakness Candidate: pervasive `tx.origin` identity binding across contracts.
  - Evidence: `ChallengeApp.sol:178`, `ChallengeApp.sol:184`, `ChallengeApp.sol:190`, `ChallengeApp.sol:196`, `ChallengeApp.sol:202`, `RollApp.sol:39`, `RollApp.sol:48`, `RollApp.sol:80`, `StateStorage.sol:45-49`, `StateStorage.sol:57`, `StateStorage.sol:61-67`.

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | ChallengeApp | external | One-time EOA registration; seeds commitments/root (`ChallengeApp.sol:215-226`, `ChallengeApp.sol:355-369`). |
| `bindPrimeManifest(bytes32)` | ChallengeApp | external | Step 1 manifest; only active challenger context (`ChallengeApp.sol:95-105`, `ChallengeApp.sol:583-587`). |
| `bindCacheManifest(bytes32)` | ChallengeApp | external | Step 2 manifest (`ChallengeApp.sol:107-116`). |
| `bindArmManifest(bytes32)` | ChallengeApp | external | Step 3 manifest (`ChallengeApp.sol:118-125`). |
| `bindRevealManifest(bytes32)` | ChallengeApp | external | Step 4 manifest (`ChallengeApp.sol:127-136`). |
| `sealRouteManifest(bytes32)` | ChallengeApp | external | Step 5 manifest (`ChallengeApp.sol:138-147`). |
| `stageRouteWindow(bytes32)` | ChallengeApp | external | Requires full manifest and zero rollApp stage mask (`ChallengeApp.sol:149-161`). |
| `sealRouteWindow(bytes32)` | ChallengeApp | external | Requires staged window digest (`ChallengeApp.sol:163-175`). |
| `primeRollAppData(bytes32)` | ChallengeApp | external `onlyRollApp` | Stage callback #1 (`ChallengeApp.sol:177-181`, `ChallengeApp.sol:228-233`). |
| `cacheRollAppData(bytes32)` | ChallengeApp | external `onlyRollApp` | Stage callback #2 (`ChallengeApp.sol:183-187`). |
| `armRollAppData(bytes32)` | ChallengeApp | external `onlyRollApp` | Stage callback #3 (`ChallengeApp.sol:189-193`). |
| `revealRollAppData(bytes32)` | ChallengeApp | external `onlyRollApp` | Stage callback #4 (`ChallengeApp.sol:195-199`). |
| `recvRollAppData(bytes32)` | ChallengeApp | external `onlyRollApp` | Final callback sets solved bit via `_applyRouteStage` (`ChallengeApp.sol:201-205`, `ChallengeApp.sol:473-475`). |
| `routeRollAppData(bytes32)` | ChallengeApp | external view `onlyRollApp` | Returns `true`; used as raw route template (`ChallengeApp.sol:91-93`, `ChallengeApp.sol:371-379`). |
| `isSolved()` | ChallengeApp | external view | Final challenge predicate (`ChallengeApp.sol:211-213`). |
| `getRoot(bytes32[])` | ChallengeApp | public pure | Utility for merkle root construction (`ChallengeApp.sol:235-243`). |
| `getProof(bytes32[],uint256)` | ChallengeApp | public pure | Always reverts (`ProofOracleDisabled`) (`ChallengeApp.sol:245-253`). |
| `hashLeafPairs(bytes32,bytes32)` | ChallengeApp | public pure | Merkle helper (`ChallengeApp.sol:255-268`). |
| `log2ceil(uint256)` | ChallengeApp | public pure | Math helper (`ChallengeApp.sol:291-307`). |
| `log2ceilBitMagic(uint256)` | ChallengeApp | public pure | Math helper (`ChallengeApp.sol:309-353`). |
| `handleState(State)` | RollApp | external | Commit route state by hashed compressed data, keyed by `tx.origin` (`RollApp.sol:32-45`). |
| `updateState(State,bytes32[])` | RollApp | external | Proof-validated finalize path (`RollApp.sol:65-95`). |
| `execState(bytes32)` | RollApp | external | Executes low-level call to destination (`RollApp.sol:47-63`). |
| `getCommitments(bytes32)` | RollApp | external view | Reads commitment keyed by `tx.origin` (`RollApp.sol:97-99`). |
| `validateState(State)` | Sequencer | public view | Checks submitter/dst/len/block height (`Sequencer.sol:54-70`). |
| `compressStateCommitments(State)` | Sequencer | external view | Produces commitment payload (`Sequencer.sol:44-52`). |
| `formatData(bytes)` | Sequencer | external pure | XOR decode/encode transformation (`Sequencer.sol:124-129`). |
| `setStateCommitments(State[])` | Sequencer | external `onlyOwner` | Writes commitments to storage (`Sequencer.sol:86-95`). |
| `setMerkleProofRoot(bytes32)` | Sequencer | external `onlyOwner` | Writes merkle root to storage (`Sequencer.sol:72-84`). |
| `setRollApp(address)` | Sequencer | external `onlyOwner` | Updates rollApp address pointer (`Sequencer.sol:97-99`). |
| `getStateCommitments()` | Sequencer | external view | Proxy read (`Sequencer.sol:28-30`). |
| `getMerkleProofRoot()` | Sequencer | external view | Proxy read (`Sequencer.sol:32-34`). |
| `getStateNonce()` | Sequencer | external view | Proxy read (`Sequencer.sol:36-38`). |
| `getStateInitialized()` | Sequencer | external view | Proxy read (`Sequencer.sol:40-42`). |
| `initialize(address,address)` | StateStorage | public | Reinitializable by owner logic branch (`StateStorage.sol:35-42`). |
| `setStateCommitments(bytes32[])` | StateStorage | public `onlyAuthorized` | Writes commitments keyed by `tx.origin` (`StateStorage.sol:60-64`). |
| `setMerkleProofRoot(bytes32)` | StateStorage | public `onlyAuthorized` | Writes root keyed by `tx.origin` (`StateStorage.sol:66-69`). |
| `setStateNonce(uint256)` | StateStorage | public `onlyAuthorized` | Writes nonce keyed by `tx.origin` (`StateStorage.sol:71-74`). |
| `getStateCommitments()` | StateStorage | external view | Reads by `tx.origin` (`StateStorage.sol:44-46`). |
| `getMerkleProofRoot()` | StateStorage | external view | Reads by `tx.origin` (`StateStorage.sol:48-50`). |
| `getStateNonce()` | StateStorage | external view | Reads by `tx.origin` (`StateStorage.sol:56-58`). |
| `getStateInitialized()` | StateStorage | external view | Global init flag (`StateStorage.sol:52-54`). |

## Scenario Candidates

### S-01 (Pattern 01: Actor -> Entity -> Asset)
Due to `tx.origin`-based learner identity tracking, an attacker-controlled intermediary contract can act on RollApp learner state via `handleState`/`updateState`/`execState` and impact stage integrity assets.
- EntryPoint: `RollApp.handleState`, `RollApp.updateState`, `RollApp.execState`.
- Evidence: `RollApp.sol:39`, `RollApp.sol:48`, `RollApp.sol:80`.
- Target Asset: `ChallengeApp` stage masks/digests and final solve bit (`ChallengeApp.sol:42-43`, `ChallengeApp.sol:473-475`).
- Status: Unverified.

### S-02 (Pattern 02: Actor Privilege Separation Violation)
Due to non-canonical initializer guard in `StateStorage.initialize`, a privileged owner context could reconfigure authorized counterparts and violate expected one-time initialization separation, impacting commitment/root integrity assets.
- EntryPoint: `StateStorage.initialize(address,address)`.
- Evidence: `StateStorage.sol:35-42`.
- Target Asset: `stateCommitments`, `merkleProofRoot`, and nonce trust assumptions (`StateStorage.sol:19-22`, `StateStorage.sol:60-74`).
- Status: Unverified (needs reachability validation in challenge call graph).

### S-03 (Pattern 03: Forced Control Between Entities)
Due to `RollApp.execState` performing low-level calls to attacker-influenced `_dst` with formatted payload, an attacker may force `RollApp` to drive `ChallengeApp` stage callbacks and impact `_rollAppStatesReceived`.
- EntryPoint: `RollApp.execState(bytes32)`.
- Evidence: `RollApp.sol:54-58`; callback targets in `ChallengeApp.sol:177-205`.
- Target Asset: final solved state bit (`ChallengeApp.sol:211-213`, `ChallengeApp.sol:473-475`).
- Status: Unverified.

### S-04 (Pattern 04: Control / Status Conflict)
Due to dependence on predicted digest/anchor status snapshots, any status desynchronization between manifest/window state and staged callback expectations may bypass intended progression controls and impact solve-state correctness.
- EntryPoint: `bind*Manifest`, `stageRouteWindow`, `sealRouteWindow`, then callback chain via RollApp execution.
- Evidence: status checks in `ChallengeApp.sol:151-167`, `ChallengeApp.sol:460-467`; anchor derivations in `ChallengeApp.sol:797-821`.
- Target Asset: route progression correctness and solve bit.
- Status: Unverified.

### S-05 (Pattern 05: Trust Boundary Crossing)
Due to the challenge accepting externally supplied state/proof data and then executing decoded calldata through `RollApp`, untrusted input may cross into trusted stage-transition logic in `ChallengeApp` and impact challenge completion.
- EntryPoint: `RollApp.updateState` or `RollApp.handleState`, followed by `RollApp.execState`.
- Evidence: `RollApp.sol:32-45`, `RollApp.sol:65-95`, `RollApp.sol:57-58`.
- Target Asset: `_rollAppStageMask/_rollAppStageDigest` and `_rollAppStatesReceived`.
- Status: Unverified.

## Quarantine

### Q-01 - Proof oracle direct abuse
- Issue: `ChallengeApp.getProof()` could theoretically expose privileged proof construction.
- Reason for quarantine: function is hard-disabled and always reverts (`ChallengeApp.sol:245-253`), so no exploitable output channel is reachable.
- Revisit if: alternate contract version enables proof generation.

### Q-02 - Direct external call to stage callbacks
- Issue: calling `primeRollAppData`/`cacheRollAppData`/`armRollAppData`/`revealRollAppData`/`recvRollAppData` directly to force solve progression.
- Reason for quarantine: all are strictly protected by `onlyRollApp` (`ChallengeApp.sol:177-205`, `ChallengeApp.sol:228-233`).
- Revisit if: `rollApp_` can be replaced or call context can spoof `msg.sender == rollApp_`.
