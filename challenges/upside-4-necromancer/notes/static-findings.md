# Static Findings — upside-4-necromancer

## Scope Note
- Requested analysis target `challenges/upside-4-necromancer/source/` is not present in the workspace.
- Static analysis evidence is grounded in `challenges/upside-4-necromancer-codex/source/*`.
- Scenario baseline: `challenges/upside-4-necromancer/notes/threat-model-scenarios.md`.

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | `syncDesk(bytes32)` | `NecromancerDesk.sol` | Raw slot write (`sstore(6, caller())`) mutates operator-related state inconsistently with closure invariants | `NecromancerDesk.sol:144-146`, `NecromancerDesk.sol:176-177` | S-04 | Unverified (high confidence logic flaw) |
| 2 | `register()` | `Challenge.sol` | One-time global challenger lock allows first-caller monopoly (shared-instance DoS/griefing) | `Challenge.sol:10-12`, `Challenge.sol:17-19` | S-02 | Unverified |
| 3 | `registerLearner()/initializeLearner()/solve()` and `learnerRouteOnly` flows | `BaseChallenge.sol`, `NecromancerRoute.sol` | Authorization identity anchored to `tx.origin` (phishable/indirect-call sensitive pattern) | `BaseChallenge.sol:22,27,41`, `NecromancerRoute.sol:20-21` | S-05 | Unverified (context-dependent) |
| 4 | `initialize(...)` in component contracts | `NecromancerVault/Packed/Archive/Desk` | External initializer without caller restriction (single-use only via route flag) | `NecromancerVault.sol:27-29`, `NecromancerPacked.sol:31-33`, `NecromancerArchive.sol:45-47`, `NecromancerDesk.sol:36-45` | S-03 | Unverified (likely mitigated by immediate deployment-init sequence) |

## Entry Point List

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| `register()` | `Challenge` | external | yes (`this.registerLearner`, `this.initializeLearner`) | none |
| `isSolved()` | `Challenge` | external view | no | none |
| `registerLearner()` | `BaseChallenge` | external | no | none |
| `initializeLearner()` | `BaseChallenge` | external | yes (`_init` deploy+init chain) | registered learner (`tx.origin`) |
| `solve()` | `BaseChallenge` | external | yes (`_verify -> desk.closureNote`) | registered+initialized learner (`tx.origin`) |
| `isRegistered(address)` | `BaseChallenge` | external view | no | none |
| `isInitialized(address)` | `BaseChallenge` | external view | no | none |
| `isSolved(address)` | `BaseChallenge` | external view | no | none |
| `targetAddress()` | `Necromancer` | external view | no | none |
| `components()` | `Necromancer` | external view | no | none |
| `initialize(...)` | `NecromancerVault` | external | no | single-init route guard only |
| `peek(bytes32)` | `NecromancerVault` | external view | no | `learnerRouteOnly` |
| `observeRoot(bytes32)` | `NecromancerVault` | external | no | `learnerRouteOnly` |
| `observeLedger(bytes32)` | `NecromancerVault` | external | no | `learnerRouteOnly` |
| `sealObservation(bytes32)` | `NecromancerVault` | external | no | `learnerRouteOnly` |
| `initialize(...)` | `NecromancerPacked` | external | no | single-init route guard only |
| `peek(bytes32)` | `NecromancerPacked` | external view | no | `learnerRouteOnly` |
| `packedBoundaryDigest()` | `NecromancerPacked` | public view | no | none |
| `targetReached()` | `NecromancerPacked` | public view | no | none |
| `stagePivot(bytes32)` | `NecromancerPacked` | external | yes (`vault.observed`, `vault.observationDigest`) | `learnerRouteOnly` |
| `stageTarget(bytes32)` | `NecromancerPacked` | external | yes (`vault.observed`, `vault.observationDigest`) | `learnerRouteOnly` |
| `commitPivot(uint64,uint64,bytes32)` | `NecromancerPacked` | external | yes (`vault.observed`) | `learnerRouteOnly` |
| `commitTarget(uint64,uint64,bytes32)` | `NecromancerPacked` | external | yes (`vault.observationDigest`) | `learnerRouteOnly` |
| `initialize(...)` | `NecromancerArchive` | external | no | single-init route guard only |
| `observeMarker(bytes32)` | `NecromancerArchive` | external | no | `learnerRouteOnly` |
| `observePayload(bytes32,bytes32)` | `NecromancerArchive` | external | no | `learnerRouteOnly` |
| `sealSurvey(bytes32)` | `NecromancerArchive` | external | no | `learnerRouteOnly` |
| `archiveNode(bytes32)` | `NecromancerArchive` | external | no | `learnerRouteOnly` |
| `stageRehydrate(uint256,bytes32)` | `NecromancerArchive` | external | yes (`packed.targetCommitted`, `vault.observed`, digest reads) | `learnerRouteOnly` |
| `rehydrateNode(bytes32)` | `NecromancerArchive` | external | yes (`packed.packedBoundaryDigest`) | `learnerRouteOnly` |
| `synchronize(bytes32)` | `NecromancerArchive` | external | yes (`packed.targetDigest`, `vault.observationDigest`) | `learnerRouteOnly` |
| `orphanPayload()` | `NecromancerArchive` | public view | no | none |
| `nodeMarker()` | `NecromancerArchive` | public view | no | none |
| `initialize(...)` | `NecromancerDesk` | external | no | single-init route guard only |
| `peek(bytes32)` | `NecromancerDesk` | external view | no | `learnerRouteOnly` |
| `scanDesk(bytes32)` | `NecromancerDesk` | external | yes (`vault.observed`, `vault.observationDigest`) | `learnerRouteOnly` |
| `bridgeDesk(bytes32)` | `NecromancerDesk` | external | no | `learnerRouteOnly` |
| `stageLane(uint8,bytes32)` | `NecromancerDesk` | external | yes (`archive.rehydrated`, `packed.targetCommitted`, digests/marker) | `learnerRouteOnly` |
| `commitLane(bytes32)` | `NecromancerDesk` | external | yes (`archive.synchronized`, `archive.syncDigest`) | `learnerRouteOnly` |
| `syncDesk(bytes32)` | `NecromancerDesk` | external | no | `learnerRouteOnly` |
| `settleDesk(bytes32)` | `NecromancerDesk` | external | yes (`archive.syncDigest`, `packed.targetDigest`, `vault.observationDigest`) | `learnerRouteOnly`, `onlyActiveOperator` |
| `closureNote(address)` | `NecromancerDesk` | external view | no | none |
| `components()` | `NecromancerBundle` | external view | no | none |
| `routeAnchor(address)` | `NecromancerBundle` | external view | yes (`vault/packed/archive/desk` read calls) | none |

## End-to-End Path Traces (Scenario-based)

### S-01: Deterministic witness path to `closureNote`
1. Learner calls `register()`.
2. `register()` self-calls lifecycle functions, deploying and initializing `Vault/Packed/Archive/Desk`.
3. Learner uses helper contract calls to satisfy `learnerRouteOnly` and progress:
   - Vault: `observeRoot -> observeLedger -> sealObservation`
   - Packed: `stagePivot -> commitPivot -> stageTarget -> commitTarget`
   - Archive: `observeMarker -> observePayload -> sealSurvey -> archiveNode -> stageRehydrate -> rehydrateNode -> synchronize`
   - Desk: `scanDesk -> bridgeDesk -> stageLane -> commitLane -> syncDesk -> settleDesk`
4. `solve()` calls `_verify()` which requires `closureNote(learner) != 0`.

Break point:
- `syncDesk` sets slot 6 (`displayOperator`) to `caller()` and also sets `bridgeActor = msg.sender`.
- `closureNote` requires `displayOperator != bridgeActor`, which fails immediately if both are set to same caller.
- Additional invariant requires `_activeOperator == bridgeActor`, but `_activeOperator` is never updated in normal flow after initialize.

Evidence:
- `NecromancerDesk.sol:144-149` (sync write + bridgeActor set)
- `NecromancerDesk.sol:176-177` (closure invariants)
- `NecromancerDesk.sol:50` (`_activeOperator` initialized only once)

Static outcome: Path is currently blocked by desk invariants.

### S-02: First-caller privilege separation violation
1. Any address can call `register()` while `challenger == address(0)`.
2. First caller locks `challenger = tx.origin`.
3. `isSolved()` uses that fixed `challenger` account only.

Evidence:
- `Challenge.sol:9-12`, `Challenge.sol:17-19`.

Static outcome: Reachable and code-level valid as shared-instance griefing/ownership lock.

### S-03: Forced control between `Packed/Archive` into `Desk`
1. `Desk.stageLane` requires `archive.rehydrated()` and `packed.targetCommitted()`.
2. `Desk.commitLane` requires `archive.synchronized()`.
3. So upstream entities can force Desk progression eligibility by producing required digests/states.

Break point:
- Even with upstream states satisfied, final closure still depends on `syncDesk/settleDesk` operator invariants.
- Same invariant conflict as S-01 blocks final asset impact.

Evidence:
- `NecromancerDesk.sol:97-100`, `NecromancerDesk.sol:123-129`, `NecromancerDesk.sol:176-177`.

Static outcome: Forced progression is reachable; terminal closure remains blocked.

### S-04: Control/Status conflict in operator state
1. `syncDesk` uses low-level storage write `sstore(6, caller())`.
2. Slot 6 corresponds to `displayOperator`, while final checks also involve `_activeOperator`.
3. `closureNote` requires both:
   - `displayOperator != bridgeActor`
   - `_activeOperator == bridgeActor`
4. `syncDesk` simultaneously sets `bridgeActor = msg.sender` and updates slot 6 to caller.

Evidence:
- `NecromancerDesk.sol:18-20` (operator variables)
- `NecromancerDesk.sol:144-149` (raw write + bridge actor set)
- `NecromancerDesk.sol:176-177` (closure invariants)

Static outcome: High-confidence logic inconsistency candidate.

### S-05: Trust boundary crossing via `tx.origin`
1. All route-gated stage functions accept any contract `msg.sender` if `tx.origin == learner`.
2. This permits broad helper-contract orchestration, including arbitrary contract logic in-stage.

Evidence:
- `NecromancerRoute.sol:20-22`.

Break/limit:
- Cross-user hijack is blocked by strict `tx.origin == learner` check.
- This is an unsafe authorization pattern generally, but direct unauthorized third-party takeover is not shown in static path.

Static outcome: Pattern present; exploit impact in this challenge context remains unverified.

## Dead Ends

### D-01 — Direct EOA interaction with component stages
Reason: `learnerRouteOnly` rejects `msg.sender == tx.origin` and `msg.sender.code.length == 0`.
Evidence: `NecromancerRoute.sol:21`.

### D-02 — Arbitrary `_activeOperator` takeover via explicit setter
Reason: no post-initialize setter exists for `_activeOperator`.
Evidence: `NecromancerDesk.sol:50`, `NecromancerDesk.sol:54-57`, `NecromancerDesk.sol:153`.

### D-03 — Bypassing final closure after `syncDesk`
Reason: `syncDesk` sets `displayOperator` to caller and `bridgeActor` to same caller; `closureNote` then fails `displayOperator != bridgeActor`.
Evidence: `NecromancerDesk.sol:144-149`, `NecromancerDesk.sol:176`.

## Checklist Coverage (Static)
- Access control: present, with significant `tx.origin` usage and global first-claim lock.
- Reentrancy: no value-transfer or callback-before-state-update pattern found.
- Arithmetic: Solidity 0.8 checked arithmetic; no unsafe `unchecked` blocks found.
- Oracle/price/signature/flashloan/proxy-specific issues: not applicable in current codebase.
- Storage risks: raw slot write in `syncDesk` is the primary finding.
- Randomness/ordering: deterministic hashes used for sequencing; no miner-randomness dependence found.
