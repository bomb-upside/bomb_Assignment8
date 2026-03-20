# Static Analysis Findings: upside-4-dirge-semantics

## Method Notes
- `AGENTS.md`의 Phase 2 / Skill 2 요구사항에 따라 `notes/threat-model-scenarios.md`의 시나리오별로 reachable entrypoint, state transition, 외부 호출, 차단 조건을 재검증했다.
- 사용자가 요청한 `skills/skill-2-static-analysis/SKILL.md`는 현재 저장소 경로에 었고, 로컬 대응 파일인 `skills/static-analysis/SKILL.md`를 기준으로 분석했다.
- 이 챌린지는 “전통적 취약점”보다는 공개된 상태 머신을 정확히 만족시키는 semantic route puzzle에 가깝다. 따라서 아래 finding은 exploitability 자체보다는 코드상 도달 가능성과 trust weakness를 중심으로 기록한다.

## Candidate Vulnerabilities

| # | Function | Issue | Evidence | Status |
|---|----------|-------|----------|--------|
| F-01 | `registerLearner()`, `initializeLearner()`, `solve()`, `learnerRouteOnly`-gated module functions | Learner identity is bound to `tx.origin`, while operational authority is delegated to any contract caller under that origin | `BaseChallenge.sol:21-27`, `BaseChallenge.sol:40-42`, `DirgeRoute.sol:18-23` | Confirmed |
| F-02 | `DirgeArithmetic.laceAsh()` -> `DirgeArithmetic.ringAsh()` | Unchecked arithmetic overflow is intentionally usable and directly feeds solve-critical state (`ashTurns`, `ashUsed`, `ashCrest`) | `DirgeArithmetic.sol:74-86`, `DirgeArithmetic.sol:107-132`, `DirgeBundle.sol:69-85` | Confirmed |
| F-03 | `DirgeRevert.sipBrass()`, `sipVelvet()`, `echoBrass()`, `echoVelvet()`, `weighVerse()` | Revert-side verification trusts externally observed panic/custom-error semantics from a fixed probe contract and turns them into verifier-accepted state | `DirgeRevert.sol:47-160`, `DirgeRevert.sol:184-220`, `DirgeBundle.sol:90-141` | Confirmed |
| F-04 | `DirgeSemantics._verify()` / `DirgeBundle.routeAnchor()` | Final solve condition trusts only module state convergence; no provenance, signature, or off-chain secret is required | `DirgeSemantics.sol:43-47`, `DirgeBundle.sol:23-141` | Confirmed |
| F-05 | `DirgeArithmetic.initialize()`, `inviteChoir()`, `DirgeRevert.initialize()` | Public one-shot wiring functions have weak access control, but no static path shows attacker-beneficial takeover after factory deployment | `DirgeArithmetic.sol:39-48`, `DirgeRevert.sol:41-45`, `DirgeFactory.sol:10-29` | Inconclusive / likely dead end |

## Entry Point List

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| `register()` | `Challenge` | `external` | `this.registerLearner()`, `this.initializeLearner()` | first-call-only via `challenger == 0` |
| `isSolved()` | `Challenge` | `external view` | none | none |
| `registerLearner()` | `BaseChallenge` | `external` | none | none, identity from `tx.origin` |
| `initializeLearner()` | `BaseChallenge` | `external` | `_init()` | requires prior registration |
| `solve()` | `BaseChallenge` | `external` | `_verify()` | requires registration + initialization |
| `targetAddress()` | `DirgeSemantics` | `external view` | none | none |
| `relics()` | `DirgeBundle` | `external view` | none | none |
| `routeAnchor(address)` | `DirgeBundle` | `external view` | view calls into arithmetic/revert modules | none |
| `deploy()` | `DirgeFactory` | `external` | deploys 4 contracts, calls `initialize()` / `inviteChoir()` | none |
| `initialize(address,bytes32)` | `DirgeArithmetic` | `external` | none | only one-shot through `_initializeRoute()` |
| `inviteChoir(address)` | `DirgeArithmetic` | `external` | none | only one-shot via `choir == 0` |
| `hum(bytes32)` | `DirgeArithmetic` | `external` | none | `learnerRouteOnly` |
| `laceEmber(uint256,bytes32)` | `DirgeArithmetic` | `external` | none | `learnerRouteOnly` + conductor + stage checks |
| `laceAsh(uint256,bytes32)` | `DirgeArithmetic` | `external` | none | `learnerRouteOnly` + conductor + stage checks |
| `ringEmber(bytes32)` | `DirgeArithmetic` | `external` | none | `learnerRouteOnly` + conductor + stage checks |
| `ringAsh(bytes32)` | `DirgeArithmetic` | `external` | none | `learnerRouteOnly` + conductor + stage checks |
| `crownEmber(bytes32)` | `DirgeArithmetic` | `external` | view call into `IDirgeRevert(choir)` | `learnerRouteOnly` + conductor + cross-module state |
| `initialize(address,address,address)` | `DirgeRevert` | `external` | none | only one-shot through `_initializeRoute()` |
| `sipBrass(bytes32)` | `DirgeRevert` | `external` | low-level call to `oracle` | `learnerRouteOnly` |
| `sipVelvet(bytes32)` | `DirgeRevert` | `external` | low-level call to `oracle` | `learnerRouteOnly` |
| `braidStatic(bytes32)` | `DirgeRevert` | `external` | arithmetic view calls | `learnerRouteOnly` |
| `echoBrass(bytes32)` | `DirgeRevert` | `external` | typed external call to `oracle` | `learnerRouteOnly` |
| `echoVelvet(bytes32)` | `DirgeRevert` | `external` | low-level call to `oracle` | `learnerRouteOnly` |
| `weighVerse(uint256,bytes32)` | `DirgeRevert` | `external` | low-level call to `oracle`, arithmetic view calls | `learnerRouteOnly` |
| `hushVerse(bytes32)` | `DirgeRevert` | `external` | arithmetic view calls | `learnerRouteOnly` |
| `triggerPanic(uint256)` | `DirgeProbe` | `external pure` | none | none |
| `triggerCustom()` | `DirgeProbe` | `external pure` | none | none |

## Scenario-Based Analysis

### S-01 -> F-04: Public semantic route reaches solve state
- Reachable EntryPoints:
  - `Challenge.register()` (`Challenge.sol:9-15`)
  - all route functions on `DirgeArithmetic` and `DirgeRevert` (`DirgeArithmetic.sol:50-159`, `DirgeRevert.sol:47-160`)
  - `BaseChallenge.solve()` (`BaseChallenge.sol:40-50`)
- Static Evidence:
  - `Challenge.register()` both records the `challenger` and triggers learner registration / initialization in one call.
  - `DirgeSemantics._verify()` does not inspect caller intent, balances, signatures, or any off-chain material. It only checks component existence and `DirgeBundle.routeAnchor(learner) != 0`.
  - `DirgeBundle.routeAnchor()` is a pure aggregation of module view state and relationship checks.
- Assessment:
  - The full solve objective is source-reachable from public entrypoints.
  - Static analysis does not show any hidden secret or privileged off-chain dependency.

### S-02 -> F-01: `tx.origin` / contract-sender split is the governing auth model
- Reachable EntryPoints:
  - `registerLearner()`, `initializeLearner()`, `solve()` (`BaseChallenge.sol:21-50`)
  - every route-gated function in arithmetic and revert modules (`DirgeArithmetic.sol:50-159`, `DirgeRevert.sol:47-160`)
- Static Evidence:
  - Base layer always sets `learner = tx.origin`.
  - `learnerRouteOnly` requires `tx.origin == learner` but rejects `msg.sender == tx.origin`, forcing a contract intermediary.
  - Neither module authenticates a specific conductor contract beyond the first caller that binds `conductor`.
- Security Interpretation:
  - The system’s effective privileged actor is not the learner EOA and not a fixed contract, but any contract the learner EOA drives as `tx.origin`.
  - This is a real trust-model weakness because it turns “must be the learner” into “must be any contract behind the learner EOA.”
- Assessment:
  - Confirmed and central to exploitability.

### S-03 -> F-04: Bundle trust can be satisfied by direct state programming
- Reachable EntryPoints:
  - `BaseChallenge.solve()` (`BaseChallenge.sol:40-50`)
  - all route functions whose outputs feed `DirgeBundle` (`DirgeArithmetic.sol:50-159`, `DirgeRevert.sol:47-160`)
- Static Evidence:
  - `_arithmeticAnchor()` checks only field values and booleans, not provenance.
  - `_revertAnchor()` likewise checks only module fields and panic/custom-error-derived notes.
  - `_couplingAnchor()` only ensures cross-module consistency, not that the route was obtained through any hidden challenge secret.
- Assessment:
  - Confirmed. This is the core reason the puzzle is solvable entirely on-chain by deterministic state progression.

### S-04 -> F-02: Overflow path is intentionally reachable, not blocked
- Reachable EntryPoints:
  - `DirgeArithmetic.laceAsh(uint256,bytes32)` (`DirgeArithmetic.sol:74-86`)
  - `DirgeArithmetic.ringAsh(bytes32)` (`DirgeArithmetic.sol:107-132`)
- Static Evidence:
  - `laceAsh()` accepts any nonzero `amount` so long as the caller is the conductor and the memo matches the current state.
  - `ringAsh()` performs unchecked addition and increments `ashTurns` if wraparound occurs.
  - There is no upper bound on `stagedAsh`.
  - Final verification requires `ashTurns > 0`, so overflow is not just possible; it is mandatory for success.
- Concrete Reachability:
  - Since `counter` is a small positive integer after initialization and checked progress, a caller can choose `stagedAsh > type(uint256).max - counter` to force wraparound.
- Assessment:
  - Confirmed. This is a statically closed arithmetic path.

### S-05 -> F-03: Revert semantics from the probe are trusted as proof material
- Reachable EntryPoints:
  - `sipBrass()`, `sipVelvet()`, `echoBrass()`, `echoVelvet()`, `weighVerse()` (`DirgeRevert.sol:47-149`)
- Static Evidence:
  - `_uncorkBrass()` low-level-calls the probe with `type(uint256).max`, expects revert data, and decodes panic selector/code from raw bytes.
  - `_uncorkVelvet()` low-level-calls the probe and decodes custom-error selector/code from raw bytes.
  - `_polishBrass()` uses typed `try/catch Panic(uint256)` as a second semantic witness.
  - `_liftVerse()` uses probe success-return data to compute `output = input + 1`.
- Assessment:
  - Confirmed. The probe is effectively a trusted semantic oracle, and its observed behavior is directly converted into solver-accepted state.

## End-to-End Path Traces

### S-01: Full public route from registration to solve
1. EOA calls `Challenge.register()`.
   - `challenger = tx.origin`
   - `registerLearner()` marks `registeredByLearner[tx.origin] = true`
   - `initializeLearner()` generates a seed and calls `_init()`
2. `_init()` deploys learner-specific arithmetic, revert, probe, and bundle contracts through the factory.
3. An attacker-controlled contract, called by the same EOA origin, becomes admissible under `learnerRouteOnly`.
4. That contract binds itself as arithmetic `conductor` via `hum()`.
5. It completes the arithmetic path:
   - `laceEmber()` -> `ringEmber()`
   - `laceAsh()` -> `ringAsh()` with overflow
6. It completes the revert path:
   - `sipBrass()` / `sipVelvet()`
   - `braidStatic()`
   - `echoBrass()` / `echoVelvet()`
   - `weighVerse()`
   - `hushVerse()`
7. It finishes arithmetic closure with `crownEmber()`.
8. EOA calls `solve()`.
   - `_verify()` calls `routeAnchor(learner)`.
   - If every required state field is set, `solvedByLearner[learner] = true`.

Asset impact: `Challenge.isSolved()` becomes true for the recorded challenger.

### S-02: Privilege split path
1. Learner identity is always the outer EOA origin.
2. Every meaningful route function rejects direct EOA calls and requires a contract caller.
3. Therefore the solver must use a contract intermediary, but the code never binds route authority to one pre-approved contract.
4. The first qualifying contract caller becomes `conductor` in each module and can continue the full progression.

Asset impact: any learner-controlled contract can stand in for the privileged route actor.

### S-03: Bundle-forced solve path
1. `solve()` only queries `_verify()`.
2. `_verify()` only queries `DirgeBundle.routeAnchor(learner)`.
3. `routeAnchor()` only checks module state and module-to-module consistency.
4. No step in this verification chain requires an owner signature, hidden preimage, or off-chain coordinator.

Asset impact: solver control reduces to producing the required view state, not breaking a separate authority boundary.

### S-04: Overflow-required arithmetic path
1. `hum()` sets initial latches and binds the conductor.
2. `laceAsh(amount, memo)` stores any chosen nonzero `amount` as `stagedAsh`.
3. `ringAsh(memo)` applies `counter += stagedAsh` in an unchecked block.
4. If chosen `amount` wraps the uint256 counter, `ashTurns += 1`.
5. `DirgeBundle._arithmeticAnchor()` later requires `ashTurns > 0`.

Asset impact: overflow is a mandatory progress primitive for the solve path.

### S-05: Probe-semantics route
1. `sipBrass()` low-level-calls `triggerPanic(type(uint256).max)` and expects panic code `0x11`.
2. `sipVelvet()` low-level-calls `triggerCustom()` and expects custom code `1`.
3. `echoBrass()` repeats the panic path through typed catch semantics.
4. `weighVerse(input, clue)` calls `triggerPanic(input)` expecting success return data for non-overflowing `input`.
5. All observed results are hashed into notes later consumed by `DirgeBundle`.

Asset impact: external revert semantics become trusted verifier material.

## Dead Ends

### D-01: Public `initialize()` and `inviteChoir()` as post-deployment takeover primitives
- Reason it appears risky:
  - `DirgeArithmetic.initialize()`, `DirgeRevert.initialize()`, and `inviteChoir()` are external and not caller-restricted.
- Why the path is statically incomplete:
  - The factory deploys fresh module instances and initializes / wires them in the same `deploy()` call.
  - There is no harness entrypoint that exposes an uninitialized learner-owned module instance before this sequence completes.
  - `DirgeRoute._initializeRoute()` is one-shot, so post-deployment reinitialization is blocked.
- Evidence:
  - `DirgeFactory.sol:10-29`
  - `DirgeRoute.sol:12-16`
- Classification:
  - Dead end for now; keep for dynamic verification only if deployment-time race assumptions change.

## Static Conclusion
- The threat-model scenarios are not speculative. Each of S-01 through S-05 has a source-complete path to solve-relevant state.
- No static evidence suggests hidden secrets or privileged off-chain dependencies.
- The highest-value findings for the next phase are:
  - F-01 `tx.origin` plus contract-sender split,
  - F-02 mandatory overflow path in `ringAsh()`,
  - F-03 trusted semantic decoding from `DirgeProbe`,
  - F-04 solver-controlled state convergence through `DirgeBundle`.
- The only notable dead end is the apparent but currently unreachable reinitialization surface around module setup.
