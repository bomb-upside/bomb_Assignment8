# FP / TP Triage: upside-4-dirge-semantics

## Method Notes
- 이 문서는 사용자의 지시에 따라 `notes/threat-model-scenarios.md`와 `notes/static-findings.md`만을 근거로 작성했다.
- `notes/dynamic-test-runs.md`는 사용하지 않았다.
- 사용자가 요청한 `skills/skill-5-fp-tp-evaluation/SKILL.md`는 현재 저장소 경로에 었고, 로컬 대응 파일인 `skills/fp-tp-evaluation/SKILL.md`를 기준으로 분류했다.
- TP 분류는 “정적 코드 증거만으로도 경로가 논리적으로 닫히고, solve 조건에 기여한다”는 경우로만 제한했다.

## Classification Table

| # | Scenario | Classification | Evidence | Notes |
|---|----------|----------------|----------|-------|
| T-01 | S-01: public semantic route from registration to solve | Inconclusive | Static path from `register()` to `solve()` exists, but exact clue/memo sequence has not yet been statically closed end-to-end in one concrete transcript | Likely solvable, but not airtight enough for TP without dynamic confirmation |
| T-02 | S-02: `tx.origin` plus contract-sender split grants route authority to arbitrary learner-controlled contracts | TP | `BaseChallenge.sol:21-27`, `BaseChallenge.sol:40-42`, `DirgeRoute.sol:18-23` | Trust-model defect is statically complete and directly contributes to reachability |
| T-03 | S-03: `DirgeBundle` trusts only module state convergence | TP | `DirgeSemantics.sol:43-47`, `DirgeBundle.sol:23-141` | Static proof is complete: final verification depends only on state, not provenance |
| T-04 | S-04: unchecked overflow in `ringAsh()` is a mandatory solve primitive | TP | `DirgeArithmetic.sol:107-132`, `DirgeBundle.sol:69-85` | Staticaly closed because caller controls `stagedAsh` and verification explicitly requires `ashTurns > 0` |
| T-05 | S-05: revert semantics from `DirgeProbe` are trusted as proof material | TP | `DirgeRevert.sol:184-220`, `DirgeBundle.sol:90-141` | Static proof is complete: observed panic/custom-error semantics are directly transformed into verifier-accepted state |
| T-06 | F-05: public one-shot initialization / wiring helpers as takeover surface | FP | `DirgeFactory.sol:10-29`, `DirgeRoute.sol:12-16` | Weak-looking surface, but no attacker-reachable takeover path remains after factory deploy sequence |

## TP Details

### T-02 — `tx.origin` / contract-sender split
**Entry point**: `registerLearner()`, `initializeLearner()`, `solve()`, and all `learnerRouteOnly` module functions  
**Path**:
1. Base layer always identifies the learner as `tx.origin`.
2. `learnerRouteOnly` then rejects direct EOA calls and instead requires a contract sender under that same origin.
3. The first qualifying contract caller can bind itself as `conductor` and continue progression.
**Impact**:
- The challenge’s effective privileged actor is any learner-controlled contract, not a fixed trusted route actor.
- This directly enables the arithmetic and revert routes that feed final verification.
**`isSolved()` contribution**:
- Yes. Without this split, the route entrypoints would not be learner-reachable in the required caller shape.
**Why TP on static evidence alone**:
- No unresolved guard remains. The predicate is explicit in `DirgeRoute.sol:18-23`.

### T-03 — State-only trust in `DirgeBundle`
**Entry point**: `solve()` after module state preparation  
**Path**:
1. `solve()` calls `_verify()`.
2. `_verify()` checks only component existence and `routeAnchor(learner) != 0`.
3. `routeAnchor()` checks only view state from `DirgeArithmetic` and `DirgeRevert`.
**Impact**:
- Provenance is irrelevant to final acceptance; only state convergence matters.
**`isSolved()` contribution**:
- Yes. This is the direct gate that flips `solvedByLearner[learner]`.
**Why TP on static evidence alone**:
- The verification code is fully explicit and self-contained.

### T-04 — Mandatory overflow route in `ringAsh()`
**Entry point**: `DirgeArithmetic.laceAsh(uint256,bytes32)` -> `DirgeArithmetic.ringAsh(bytes32)`  
**Path**:
1. `laceAsh()` allows any nonzero staged amount if the caller is the bound conductor and memo matches.
2. `ringAsh()` performs unchecked addition on `counter`.
3. If wraparound occurs, `ashTurns` increments.
4. `DirgeBundle._arithmeticAnchor()` requires `ashTurns() != 0`.
**Impact**:
- Overflow is transformed into solve-critical state.
**`isSolved()` contribution**:
- Yes. `ashTurns > 0` is mandatory for nonzero `routeAnchor()`.
**Why TP on static evidence alone**:
- The caller controls `amount`, there is no upper bound, and the verification requirement is explicit. This is an airtight static proof.

### T-05 — Trusted probe semantics
**Entry point**: `sipBrass()`, `sipVelvet()`, `echoBrass()`, `echoVelvet()`, `weighVerse()`  
**Path**:
1. `DirgeRevert` low-level-calls or typed-calls the fixed `oracle` probe.
2. It decodes raw revert selectors, panic codes, or success-return data.
3. It hashes those observations into notes and flags.
4. `DirgeBundle` later accepts those notes and flags as verification material.
**Impact**:
- External semantic observations become trusted state in the solve predicate.
**`isSolved()` contribution**:
- Yes. `_revertAnchor()` and `_couplingAnchor()` require these fields.
**Why TP on static evidence alone**:
- The trust edge and its contribution to verification are explicit and complete in code.

## FP Details

### T-06 — Public one-shot initialization / wiring helpers
**Candidate**:
- `DirgeArithmetic.initialize()`
- `DirgeArithmetic.inviteChoir()`
- `DirgeRevert.initialize()`
**Why it looks risky**:
- These functions are externally callable and have weak-looking access control.
**Blocking reason**:
1. `DirgeFactory.deploy()` creates fresh instances and immediately initializes / wires them in one call path.
2. `DirgeRoute._initializeRoute()` permanently blocks reinitialization after the first successful call.
3. No harness entrypoint statically exposes a learner-owned uninitialized instance before the factory finishes its sequence.
**Evidence**:
- `DirgeFactory.sol:10-29`
- `DirgeRoute.sol:12-16`
**Classification**:
- FP for the currently reachable challenge path.

## Inconclusive

### T-01 — Full semantic route from registration to solve
**Blocking question**:
- Can one attacker-controlled contract compute and satisfy every clue/memo in the required order without any hidden dependency or subtle cross-step collision?
**Why not TP yet**:
- Static analysis proves that all required building blocks are public and state-based.
- But this document set does not yet include a single fully instantiated memo/clue chain proving that every stage can be completed without contradiction.
**Why not FP**:
- The source does not show any definitive blocker either.
- The challenge is clearly designed around satisfying these public state transitions.
**Next step**:
- Implement a single conductor contract and derive each memo/clue on-chain in order.
**Priority**:
- High.

## Exploit Strategy Decision

### Static decision
- The challenge does not currently justify a “single isolated bug” exploit strategy.
- The likely route is a chained semantic solve:
  1. use T-02 to operate through a learner-controlled contract,
  2. use T-04 to satisfy the arithmetic overflow requirement,
  3. use T-05 to satisfy the revert/probe semantic requirements,
  4. rely on T-03 so that this state convergence is sufficient for `solve()`.

### Selected interpretation
- Chained TP path with one remaining Inconclusive item:
  - T-02, T-03, T-04, and T-05 are statically real and solve-relevant.
  - T-01 remains the end-to-end integration question that should be closed in dynamic analysis.
