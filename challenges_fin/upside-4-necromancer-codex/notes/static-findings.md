# Static Analysis Findings: upside-4-necromancer

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | `syncDesk(bytes32)` | `NecromancerDesk` | Fixed-slot assembly write (`sstore(6, caller())`) can overwrite `_activeOperator` by storage layout order, enabling operator role takeover by `bridgeActor`. | `source/NecromancerDesk.sol:19,54-57,138-151,153-154`, `source/NecromancerRoute.sol:9-10` | S-01, S-02 | Unverified (High confidence) |
| 2 | `registerLearner()`, `initializeLearner()`, `solve()`, all `learnerRouteOnly` paths | `BaseChallenge`, `NecromancerRoute`, components | Authorization identity is `tx.origin`-based, allowing contract-mediated execution context crossing (phishing/proxy style risk model). | `source/BaseChallenge.sol:21-43`, `source/NecromancerRoute.sol:18-23` | S-04, S-05 | Unverified (Design-risk, context dependent) |
| 3 | `peek(bytes32)` trio | `NecromancerVault`, `NecromancerPacked`, `NecromancerDesk` | Route-gated arbitrary storage read leaks private slot values used to reconstruct witness/digest pipeline. | `source/NecromancerVault.sol:38-42`, `source/NecromancerPacked.sol:42-46`, `source/NecromancerDesk.sol:59-63` | S-03 | Unverified (Likely intended puzzle mechanic) |

## Entry Point List

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| `register()` | `Challenge` | external | yes (`this.registerLearner()`, `this.initializeLearner()`) | `challenger == address(0)` |
| `isSolved()` | `Challenge` | external view | no | none |
| `registerLearner()` | `BaseChallenge` | external | no | none (`learner = tx.origin`) |
| `initializeLearner()` | `BaseChallenge` | external | no | `registeredByLearner[tx.origin]` |
| `solve()` | `BaseChallenge` | external | no | registered + initialized |
| `isRegistered(address)` | `BaseChallenge` | external view | no | none |
| `isInitialized(address)` | `BaseChallenge` | external view | no | none |
| `isSolved(address)` | `BaseChallenge` | external view | no | none |
| `problemName()` | `Necromancer` | public pure | no | none |
| `problemHash()` | `Necromancer` | public pure | no | none |
| `targetAddress()` | `Necromancer` | external view | no | none |
| `components()` | `Necromancer` | external view | no | none (lookup by `tx.origin`) |
| `initialize(address,bytes32)` | `NecromancerVault` | external | no | one-time route init |
| `peek(bytes32)` | `NecromancerVault` | external view | no | `learnerRouteOnly` |
| `observeRoot(bytes32)` | `NecromancerVault` | external | no | `learnerRouteOnly` + stage |
| `observeLedger(bytes32)` | `NecromancerVault` | external | no | `learnerRouteOnly` + stage |
| `sealObservation(bytes32)` | `NecromancerVault` | external | no | `learnerRouteOnly` + stage |
| `initialize(address,bytes32,address)` | `NecromancerPacked` | external | no | one-time route init |
| `peek(bytes32)` | `NecromancerPacked` | external view | no | `learnerRouteOnly` |
| `packedBoundaryDigest()` | `NecromancerPacked` | public view | no | none |
| `targetReached()` | `NecromancerPacked` | public view | no | none |
| `stagePivot(bytes32)` | `NecromancerPacked` | external | yes (`INecromancerVault`) | `learnerRouteOnly` + stage |
| `stageTarget(bytes32)` | `NecromancerPacked` | external | yes (`INecromancerVault`) | `learnerRouteOnly` + stage |
| `commitPivot(uint64,uint64,bytes32)` | `NecromancerPacked` | external | yes (`INecromancerVault`) | `learnerRouteOnly` + stage |
| `commitTarget(uint64,uint64,bytes32)` | `NecromancerPacked` | external | yes (`INecromancerVault`) | `learnerRouteOnly` + stage |
| `initialize(address,bytes32,address,address)` | `NecromancerArchive` | external | no | one-time route init |
| `observeMarker(bytes32)` | `NecromancerArchive` | external | no | `learnerRouteOnly` + stage |
| `observePayload(bytes32,bytes32)` | `NecromancerArchive` | external | no | `learnerRouteOnly` + stage |
| `sealSurvey(bytes32)` | `NecromancerArchive` | external | no | `learnerRouteOnly` + stage |
| `archiveNode(bytes32)` | `NecromancerArchive` | external | no | `learnerRouteOnly` + stage |
| `stageRehydrate(uint256,bytes32)` | `NecromancerArchive` | external | yes (`INecromancerPacked`, `INecromancerVault`) | `learnerRouteOnly` + stage |
| `rehydrateNode(bytes32)` | `NecromancerArchive` | external | yes (`INecromancerPacked`) | `learnerRouteOnly` + stage |
| `synchronize(bytes32)` | `NecromancerArchive` | external | yes (`INecromancerPacked`, `INecromancerVault`) | `learnerRouteOnly` + stage |
| `orphanPayload()` | `NecromancerArchive` | public view | no | none |
| `nodeMarker()` | `NecromancerArchive` | public view | no | none |
| `initialize(address,address,bytes32,address,address,address)` | `NecromancerDesk` | external | no | one-time route init |
| `peek(bytes32)` | `NecromancerDesk` | external view | no | `learnerRouteOnly` |
| `scanDesk(bytes32)` | `NecromancerDesk` | external | yes (`INecromancerVault`) | `learnerRouteOnly` + stage |
| `bridgeDesk(bytes32)` | `NecromancerDesk` | external | no | `learnerRouteOnly` + stage |
| `stageLane(uint8,bytes32)` | `NecromancerDesk` | external | yes (`INecromancerArchive`, `INecromancerPacked`) | `learnerRouteOnly` + stage |
| `commitLane(bytes32)` | `NecromancerDesk` | external | yes (`INecromancerArchive`) | `learnerRouteOnly` + stage |
| `syncDesk(bytes32)` | `NecromancerDesk` | external | no | `learnerRouteOnly` + stage |
| `settleDesk(bytes32)` | `NecromancerDesk` | external | yes (`INecromancerArchive`, `INecromancerPacked`, `INecromancerVault`) | `learnerRouteOnly` + `onlyActiveOperator` |
| `closureNote(address)` | `NecromancerDesk` | external view | no | post-condition gate |
| `components()` | `NecromancerBundle` | external view | no | none |
| `routeAnchor(address)` | `NecromancerBundle` | external view | yes (view calls to interfaces) | none |

## Vulnerability Class Checklist

| Class | Result | Notes |
|------|--------|-------|
| Access Control | Present | `tx.origin` auth model and desk operator write candidate |
| Reentrancy | Absent | No payable/send/callback interaction pattern |
| Arithmetic | Absent | Solidity 0.8 checked arithmetic; no `unchecked` |
| Oracle / Price | N/A | No oracle/pricing logic |
| Signature / Permit | N/A | No signature flow |
| Flash Loan | N/A | No lending/flash accounting |
| Delegatecall / Proxy | Absent (runtime) | clone library exists but not reachable |
| ERC20 / Token quirks | N/A | No token transfer logic |
| Storage | Present | `sstore(6, caller())` fixed-slot mutation |
| Randomness / Ordering | Low relevance | deterministic hashes only |
| Trust Assumptions | Present | heavy cross-entity digest trust + origin-based auth |

## End-to-End Path Traces

### S-01: Fixed-slot write to operator state
1. Learner registers and initializes challenge via `register()`.
   Evidence: `source/Challenge.sol:9-15`
2. Learner helper contract (same `tx.origin`) advances staged pipeline to desk sync preconditions.
   Evidence: `source/NecromancerRoute.sol:18-23`, `source/NecromancerVault.sol:44-93`, `source/NecromancerPacked.sol:58-150`, `source/NecromancerArchive.sol:57-179`, `source/NecromancerDesk.sol:65-136`
3. `syncDesk` checks receipt and executes `sstore(6, caller())`; then also sets `bridgeActor = msg.sender`.
   Evidence: `source/NecromancerDesk.sol:141-149`
4. By declaration order, slot 6 corresponds to `_activeOperator`:
   slot0=`learner`+`routeInitialized`, slot1=`vault`, slot2=`packed`, slot3=`archive`, slot4=`seed`, slot5=`displayOperator`, slot6=`_activeOperator`.
   Evidence: `source/NecromancerRoute.sol:9-10`, `source/NecromancerDesk.sol:13-21`
5. Same caller can satisfy `onlyActiveOperator` and call `settleDesk`, then `closureNote != 0` path becomes reachable.
   Evidence: `source/NecromancerDesk.sol:54-57,153-171,173-191`, `source/Necromancer.sol:58-62`

Conclusion: statically reachable candidate path to solve asset; requires dynamic confirmation.

### S-02: Privilege separation violation
1. Intended restriction: settlement only for active operator.
   Evidence: `source/NecromancerDesk.sol:54-57,153`
2. `syncDesk` writes caller into slot 6 and sets same caller as `bridgeActor`.
   Evidence: `source/NecromancerDesk.sol:144-149`
3. If slot 6=`_activeOperator`, bridge actor gains operator-only action right, collapsing role separation.
   Evidence: `source/NecromancerDesk.sol:19,176-177`

Conclusion: static evidence supports role separation bypass hypothesis.

### S-03: Forced control chain across entities
1. Desk lane stage/commit requires Archive+Packed digests and flags.
   Evidence: `source/NecromancerDesk.sol:97-129`
2. Archive rehydrate/sync requires Vault observation + Packed target commit.
   Evidence: `source/NecromancerArchive.sol:109-179`
3. Packed target commit requires Vault observation digest chain.
   Evidence: `source/NecromancerPacked.sol:58-150`
4. Deterministic hash inputs are from on-chain readable state + caller context; helper can derive receipts.
   Evidence: all hash constructions above, plus `peek` helpers (`source/NecromancerVault.sol:38-42`, `source/NecromancerPacked.sol:42-46`, `source/NecromancerDesk.sol:59-63`)

Conclusion: no static blocker for orchestrating full chain.

### S-04: Control/Status conflict (`tx.origin` + contract caller)
1. Route requires `tx.origin == learner` and contract caller.
   Evidence: `source/NecromancerRoute.sol:20-21`
2. This design intentionally allows intermediary helper contracts to act with learner session authority.
   Evidence: same modifier used on all stage mutators
3. Outsider with different origin cannot pass gate.
   Evidence: `source/NecromancerRoute.sol:20`

Conclusion: design-risk confirmed; direct outsider bypass not statically confirmed.

### S-05: Trust boundary crossing on lifecycle API
1. Lifecycle APIs are externally callable; identity is not `msg.sender` but `tx.origin`.
   Evidence: `source/BaseChallenge.sol:21-43`
2. Arbitrary contract can trigger these functions during learner-origin transaction.
   Evidence: `source/Challenge.sol:13-14`, `source/BaseChallenge.sol:22,27,41`
3. Without victim-origin transaction, attacker cannot directly modify victim learner state.
   Evidence: same lines above

Conclusion: trust boundary crossing exists; exploitability depends on social/proxy context.

## Dead Ends

### D-01 — Direct outsider progression in components
Reason: blocked by `tx.origin != learner` and contract-only caller checks.
Evidence: `source/NecromancerRoute.sol:20-21`

### D-02 — Re-initialize route to change learner
Reason: `_initializeRoute` one-time guard.
Evidence: `source/NecromancerRoute.sol:12-16`

### D-03 — Clone confusion via `NecromancerClones`
Reason: no reachable callsite invokes `clone`.
Evidence: `source/NecromancerClones.sol:4-21` + no reference from runtime contracts

### D-04 — Solve without desk closure
Reason: `_verify` hard-requires non-zero `closureNote(learner)` and valid component addresses.
Evidence: `source/Necromancer.sol:58-62`
