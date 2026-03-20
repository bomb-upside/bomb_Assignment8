# Static Analysis Findings: upside-4-afterimage-transit

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | `register()` | `Challenge` | One-time challenger slot can be claimed by first caller (`tx.origin`) | `source/Challenge.sol:9-12` | S-02 | Unverified |
| 2 | `registerLearner()` / `initializeLearner()` | `BaseChallenge` | Public lifecycle functions rely on `tx.origin` and can be called outside `register()` UX | `source/BaseChallenge.sol:21-38` | S-06 | Unverified |
| 3 | `initialize()` / `linkShade()` / `linkWake()` | `AfterimageReturndata` / `AfterimageTransient` | Initialization/link functions have no caller-role check (only one-time guards) | `source/AfterimageReturndata.sol:46-68`, `source/AfterimageTransient.sol:41-44` | S-04 | Unverified |
| 4 | `deploy(address,bytes32)` | `AfterimageFactory` | Unrestricted deployment of full module sets (possible trust-surface expansion) | `source/AfterimageFactory.sol:18-36` | S-03 | Unverified |
| 5 | `liftVeil()` and first route-bound calls | `AfterimageReturndata` / `AfterimageTransient` | First contract caller becomes sticky operator (`usher`) for route | `source/AfterimageReturndata.sol:231-238`, `source/AfterimageTransient.sol:176-183` | S-05 | Unverified |
| 6 | `tasteWake()` | `AfterimageReturndata` | Oversize returndata handling depends on revert side-effect (`sawCapRevert`) | `source/AfterimageReturndata.sol:94-107`, `source/AfterimageReturndata.sol:194-205` | S-07 | Unverified |

## Entry Point List

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| `register()` | `Challenge` | external | yes (`this.registerLearner`, `this.initializeLearner`) | `require(challenger == address(0))` |
| `isSolved()` | `Challenge` | external view | no | none |
| `registerLearner()` | `BaseChallenge` | external | no | none (`tx.origin`만 식별) |
| `initializeLearner()` | `BaseChallenge` | external | yes (`_init` via override) | `registeredByLearner[tx.origin]` 필요 |
| `solve()` | `BaseChallenge` | external | yes (`_verify` via override) | registered + initialized 필요 |
| `isSolved(address)` | `BaseChallenge` | external view | no | none |
| `isRegistered(address)` | `BaseChallenge` | external view | no | none |
| `isInitialized(address)` | `BaseChallenge` | external view | no | none |
| `targetAddress()` | `AfterimageTransit` | external view | no | none |
| `deploy(address,bytes32)` | `AfterimageFactory` | external | yes (new contracts + link + bind) | none |
| `initialize(address,bytes32,address,address)` | `AfterimageReturndata` | external | no | none (internal one-time guard only) |
| `linkShade(address)` | `AfterimageReturndata` | external | no | one-time bind guard (`shadeModule==0`) |
| `liftVeil(bytes32,bytes32)` | `AfterimageReturndata` | external | no | `learnerRouteOnly` + hash checks |
| `tasteWake(uint256,bytes32)` | `AfterimageReturndata` | external | yes (`oversizeOracle.fingerprint`, self-call `relayBounce`) | `learnerRouteOnly` + hash/phase checks |
| `windSpool(uint256,bytes32,bytes32)` | `AfterimageReturndata` | external | yes (`IAfterimageTransient` read calls) | `learnerRouteOnly` + hash/phase checks |
| `sipSpool(bytes32)` | `AfterimageReturndata` | external | yes (`boundedOracle.blobWords`) | `learnerRouteOnly` + hash/phase checks |
| `lacquerSpool(bytes32)` | `AfterimageReturndata` | external | yes (`IAfterimageTransient` read calls) | `learnerRouteOnly` + hash/phase checks |
| `relayBounce(uint8,uint256)` | `AfterimageReturndata` | external | yes (`oversizeOracle.blobWords`) | `msg.sender == address(this)` + source check |
| `linkWake(address)` | `AfterimageTransient` | external | no | one-time bind guard (`wakeModule==0`) |
| `tieRibbon(bytes32,bytes32)` | `AfterimageTransient` | external | no | `learnerRouteOnly` + hash checks |
| `pressGlass(bytes32)` | `AfterimageTransient` | external | yes (`IAfterimageReturndata` read + harness calls) | `learnerRouteOnly` + hash/phase checks |
| `echoGlass(bytes32,bytes32)` | `AfterimageTransient` | external | yes (`IAfterimageReturndata` read + harness call) | `learnerRouteOnly` + hash/phase checks |
| `pinLantern(bytes32,bytes32)` | `AfterimageTransient` | external | yes (`IAfterimageReturndata` read + harness calls) | `learnerRouteOnly` + hash/phase checks |
| `snuffLantern(bytes32)` | `AfterimageTransient` | external | yes (`IAfterimageReturndata` read + harness calls) | `learnerRouteOnly` + hash/phase checks |
| `nameNight(bytes32)` | `AfterimageTransient` | external | yes (`IAfterimageReturndata` read calls) | `learnerRouteOnly` + hash/phase checks |
| `openDraft()` | `AfterimageHarness` | external | no | none |
| `openThenAbort()` | `AfterimageHarness` | external | no | none |
| `openThenSettle()` | `AfterimageHarness` | external | no | none |
| `clearDraft()` | `AfterimageHarness` | external | no | none |
| `draftOpen()` | `AfterimageHarness` | external view | no | `msg.sender == _observer` |
| `bindLab(address)` | `AfterimageOracleBounded` | external | no | `msg.sender == controller` |
| `blobWords(uint256,bytes32)` | `AfterimageOracleBounded` | external view | no | `boundLab[msg.sender]` |
| `bindLab(address)` | `AfterimageOracleOversize` | external | no | `msg.sender == controller` |
| `blobWords(uint256,bytes32)` | `AfterimageOracleOversize` | external view | no | `boundLab[msg.sender]` |
| `fingerprint(uint256,bytes32)` | `AfterimageOracleOversize` | external view | no | `boundLab[msg.sender]` |
| `components()` | `AfterimageBundle` | external view | no | none |
| `routeAnchor(address)` | `AfterimageBundle` | external view | yes (view calls to both modules) | none |

## End-to-End Path Traces

### S-01: Contract-orchestrated route completion to solved state
1. Learner calls `Challenge.register()`.
   - `challenger = tx.origin` and learner registration/initialization triggered (`source/Challenge.sol:9-15`).
2. `initializeLearner()` triggers `_init` -> factory deploys modules and bundle mapping is set (`source/BaseChallenge.sol:26-35`, `source/AfterimageTransit.sol:34-39`, `source/AfterimageFactory.sol:22-36`).
3. Learner-origin transaction calls attacker-controlled orchestrator contract; orchestrator calls module entrypoints as contract caller.
   - `learnerRouteOnly` 통과 조건: `tx.origin == learner`, `msg.sender` is contract (`source/AfterimageRoute.sol:24-26`).
4. Route sequence must satisfy all hash/phase checks in Returndata + Transient (`source/AfterimageReturndata.sol:70-192`, `source/AfterimageTransient.sol:46-174`).
5. If module states satisfy bundle anchors, `solve()` sets `solvedByLearner[learner] = true` (`source/AfterimageTransit.sol:41-46`, `source/BaseChallenge.sol:45-47`).
6. `Challenge.isSolved()` returns true for challenger (`source/Challenge.sol:17-19`).

Asset impact: reachable path to final solve bit exists (intended path).

### S-02: Challenger slot front-run claim
1. Any EOA can call `register()` while `challenger == address(0)` (`source/Challenge.sol:9-11`).
2. First caller becomes permanent `challenger` for this instance (`source/Challenge.sol:11`).
3. Later users cannot call `register()` again (revert on require).

Asset impact: who receives solve credit is fixed by first caller.
Blocking check: only one-time gate exists; no designated owner/allowlist.

### S-03: Forced entity creation via unrestricted factory
1. Any account calls `AfterimageFactory.deploy(learner, seed)` directly (`source/AfterimageFactory.sol:18-21`).
2. New module set is created and internally linked (`source/AfterimageFactory.sol:22-35`).
3. However, this path does not write `AfterimageTransit.bundleByLearner` mappings.

Break point: challenge verification reads mappings in `AfterimageTransit`, not arbitrary externally deployed bundle (`source/AfterimageTransit.sol:42-45`).
Asset impact: no direct path to `solvedByLearner`.

### S-04: Unrestricted initialize/link status race
1. Candidate path assumes attacker initializes/binds module before intended caller.
2. `initialize`/`link*` lack role checks (`source/AfterimageReturndata.sol:46-68`, `source/AfterimageTransient.sol:41-44`).
3. In actual flow, these are executed immediately in same `deploy()` transaction after contract creation (`source/AfterimageFactory.sol:22-31`).

Break point: no interleaving transaction window during deployment; post-deploy re-initialize is blocked by `_initializeRoute` one-time guard (`source/AfterimageRoute.sol:16-19`).
Asset impact: static-only 관점에서 exploitable path 미확정.

### S-05: Trust-boundary crossing through sticky `usher`
1. First valid module call sets `usher = msg.sender` (`source/AfterimageReturndata.sol:231-235`, `source/AfterimageTransient.sol:176-180`).
2. All subsequent calls must come from same contract (`OperatorMismatch` otherwise).
3. This enables a user-controlled orchestrator contract to own route context.

Break/limit: still requires `tx.origin == learner`; third-party unrelated attacker cannot satisfy this without learner-origin transaction (`source/AfterimageRoute.sol:24`).
Asset impact: orchestration power exists but appears intended.

### S-06: Direct BaseChallenge lifecycle calls outside `register()`
1. User calls `registerLearner()` and `initializeLearner()` directly (`source/BaseChallenge.sol:21-38`).
2. Learner state can be prepared without setting `challenger`.
3. Even if `solve()` succeeds for that learner, `Challenge.isSolved()` additionally requires `challenger != 0` and matching challenger key (`source/Challenge.sol:17-19`).

Break point: challenge-level success still gated by `register()` side effect on `challenger`.
Asset impact: alternate setup path exists; final bypass는 확인되지 않음.

### S-07: `tasteWake()` cap/revert desynchronization
1. `tasteWake` enforces `words == oversizeWords` and computes fingerprint (`source/AfterimageReturndata.sol:88-97`).
2. It self-calls `relayBounce(1, words)`; `relayBounce` reverts if returndata size exceeds `cap` (`source/AfterimageReturndata.sol:98-104`, `source/AfterimageReturndata.sol:201-205`).
3. On revert, `sawCapRevert = true` is set and required for progress (`source/AfterimageReturndata.sol:99-104`).

Observation: with constants (`cap=0x400`, `oversizeWords=128`), oversize oracle returndata is expected to exceed cap, so revert path appears deterministic.
Asset impact: bypass보다는 intended proof step로 보임.

## Dead Ends

### D-01 — `AfterimageFactory.deploy` direct abuse does not flip solved
- Reason: `_verify` uses learner-mapped bundle from `AfterimageTransit`, not arbitrary externally deployed instances.
- Evidence: `source/AfterimageTransit.sol:42-46`.

### D-02 — Re-initializing `AfterimageReturndata` after deployment
- Reason: `_initializeRoute` has one-time guard `routeInitialized`; second call reverts `Accessgrant`.
- Evidence: `source/AfterimageRoute.sol:16-19`, call site `source/AfterimageReturndata.sol:46-47`.

### D-03 — Forcing oracle output as unbound caller
- Reason: oracle data functions require caller to be bound lab.
- Evidence: `source/AfterimageOracle.sol:20-23`, `source/AfterimageOracle.sol:52-59`.

### D-04 — Cross-actor operator takeover mid-route
- Reason: once `usher` is set, different caller reverts `OperatorMismatch`.
- Evidence: `source/AfterimageReturndata.sol:231-238`, `source/AfterimageTransient.sol:176-183`.

## Static Verdict (Phase 2a)
- `isSolved()` reachable path: Yes (S-01 trace).
- High-signal candidates for dynamic validation next:
  - `register()` first-caller ownership semantics (S-02).
  - `tx.origin`-coupled route/orchestration model (S-01/S-05/S-06).
  - Unrestricted init/link surfaces vs actual deploy atomicity (S-04).
