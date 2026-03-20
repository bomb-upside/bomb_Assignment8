# Threat Model & Scenarios: upside-4-wraith-switchyard

## 6-Axis Classification

### Actor

- Actor: Learner EOA (`tx.origin`)
- Privilege: registration, initialization, solve identity root.
- Evidence: `source/Challenge.sol:9-15`, `source/BaseChallenge.sol:21-43`

- Actor: Operator contract (attacker-controlled callable contract candidate)
- Privilege: executes routed stage calls where EOA direct-call is rejected.
- Evidence: `source/WraithRoute.sol:21-22`, `source/WraithKernel.sol:172-183`, `source/WraithSurvey.sol:285-296`

- Actor: WraithFactory
- Privilege: creates and initializes all learner module instances.
- Evidence: `source/WraithFactory.sol:26-48`

- Actor: Courier constructor caller (`WraithCourier`-like transient address)
- Privilege: can satisfy `code.length == 0` condition at `finalizeWindow` call time.
- Evidence: `source/WraithGate.sol:125-137`, `source/WraithGate.sol:167-171`

### Entity

- Entity: `Challenge` + `WraithSwitchyard`
- Role: lifecycle frontend, component registry, and final `_verify` gateway.
- Boundary: learner-scoped mappings keyed by `tx.origin` identity.
- Evidence: `source/Challenge.sol:9-19`, `source/WraithSwitchyard.sol:14-20`, `source/WraithSwitchyard.sol:60-65`

- Entity: `WraithKernel`
- Role: staged kernel state progression and state-key settlement.
- Boundary: `learnerRouteOnly` plus operator pinning.
- Evidence: `source/WraithKernel.sol:53-156`, `source/WraithKernel.sol:172-183`

- Entity: `WraithSurvey`
- Role: candidate profiling and dispatch completion state.
- Boundary: `learnerRouteOnly` and operator pinning.
- Evidence: `source/WraithSurvey.sol:82-118`, `source/WraithSurvey.sol:120-248`, `source/WraithSurvey.sol:285-296`

- Entity: `WraithContextLogic` / `WraithContextProxy`
- Role: direct/delegate context write system.
- Boundary: owner route checks and staged sender binding.
- Evidence: `source/WraithContext.sol:55-230`, `source/WraithContext.sol:232-236`, `source/WraithContext.sol:293-297`

- Entity: `WraithGate`
- Role: courier binding and window sealing gate.
- Boundary: mixed route checks, constructor-time caller assumptions.
- Evidence: `source/WraithGate.sol:38-164`

- Entity: `WraithBundle`
- Role: read-only aggregate verifier for all module seals.
- Boundary: fails closed to zero anchor when any component invariant fails.
- Evidence: `source/WraithBundle.sol:43-59`, `source/WraithBundle.sol:61-224`

### Asset

- Asset: `solvedByLearner[learner]`
- Impact: direct challenge completion state used by external `isSolved()`.
- Evidence: `source/BaseChallenge.sol:11`, `source/BaseChallenge.sol:45-50`, `source/Challenge.sol:17-19`

- Asset: learner component address mapping set
- Components: `bundle/kernel/survey/logic/proxy/gate` and `targetValue`.
- Impact: incorrect component graph blocks or corrupts verify path.
- Evidence: `source/WraithSwitchyard.sol:14-20`, `source/WraithSwitchyard.sol:51-58`

- Asset: module stage and digest states
- Kernel: `auditSeen/staticSeen/delegateSeen/settled`, `stateKey/expectedStateKey`.
- Survey: `surveyCommitted`, `dispatchMask`, `dispatchDigest`.
- Context: `usedDirectPath/usedDelegatePath`, `value`, `contextDigest`, actor traces.
- Gate: `surveyFailed/bound/constructorPassed/windowSealed`, `courier`, `entrySize`.
- Evidence: `source/WraithKernel.sol:24-35`, `source/WraithSurvey.sol:24-35`, `source/WraithContext.sol:19-27`, `source/WraithGate.sol:17-29`

- Asset: final anchor `routeAnchor(learner) != 0`
- Impact: mandatory prerequisite for `_verify` success in `solve()`.
- Evidence: `source/WraithSwitchyard.sol:60-65`, `source/WraithBundle.sol:43-59`

### Flow

- Flow: learner setup
- `register()` -> `registerLearner()` -> `initializeLearner()` -> `_init()` -> `factory.deploy(...)`.
- Evidence: `source/Challenge.sol:9-15`, `source/BaseChallenge.sol:21-37`, `source/WraithSwitchyard.sol:46-58`, `source/WraithFactory.sol:26-48`

- Flow: kernel path
- `auditCall` -> `guardStatic` -> `pulseDelegate` -> `settleKernel`.
- Evidence: `source/WraithKernel.sol:53-156`

- Flow: survey path
- `survey` (all slots) -> `sealSurvey` -> staged/commit operations for silent, precompile, live.
- Evidence: `source/WraithSurvey.sol:82-171`, `source/WraithSurvey.sol:173-248`

- Flow: context dual path
- Direct path on logic: `stageContext` -> `bindContext` -> `armContext` -> `writeContext`.
- Delegate path via proxy: `mirrorStage` -> `mirrorBind` -> `mirrorArm` -> `mirrorWrite`.
- Evidence: `source/WraithContext.sol:55-230`, `source/WraithContext.sol:259-291`

- Flow: gate path
- `openWindow` -> `bindCourier` -> `stageCursor` -> constructor-time `finalizeWindow` -> `sealWindow`.
- Evidence: `source/WraithGate.sol:38-164`, `source/WraithGate.sol:167-171`

- Flow: completion
- `solve()` calls `_verify`, which reads bundle anchor result.
- Evidence: `source/BaseChallenge.sol:40-50`, `source/WraithSwitchyard.sol:60-65`

### Status

- Status: registration and initialization must be true before solve.
- Evidence: `source/BaseChallenge.sol:42-44`

- Status: kernel stage flags are strictly ordered.
- Evidence: `source/WraithKernel.sol:55`, `source/WraithKernel.sol:74`, `source/WraithKernel.sol:92`, `source/WraithKernel.sol:119`

- Status: survey must be committed before staged operations; completion requires all 3 bits in `dispatchMask`.
- Evidence: `source/WraithSurvey.sol:78-80`, `source/WraithSurvey.sol:175-177`, `source/WraithSurvey.sol:240`

- Status: context write requires staged actor continuity (`stagedSender`) and arm/bind readiness.
- Evidence: `source/WraithContext.sol:96-123`, `source/WraithContext.sol:155-160`

- Status: gate requires `surveyFailed` before binding courier; seal requires constructor pass + runtime code existence.
- Evidence: `source/WraithGate.sol:70-79`, `source/WraithGate.sol:136-142`

### Control

- Control: route-only guard (`tx.origin == learner` and contract caller only)
- Evidence: `source/WraithRoute.sol:18-22`

- Control: actor continuity pinning
- Kernel/Summary `operator` lock and context `stagedSender` lock.
- Evidence: `source/WraithKernel.sol:172-183`, `source/WraithSurvey.sol:285-296`, `source/WraithContext.sol:99-100`

- Control: keccak-linked memo/ticket proofs for stage transitions
- Evidence: `source/WraithKernel.sol:57-61`, `source/WraithSurvey.sol:127-139`, `source/WraithContext.sol:103-112`, `source/WraithGate.sol:81-93`

- Candidate weak controls for next phase
- Broad `tx.origin` trust surface.
- No explicit ACL on `WraithKernel.bindModules`.
- Evidence: `source/BaseChallenge.sol:21-43`, `source/WraithRoute.sol:20-22`, `source/WraithKernel.sol:44-51`

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register` | Challenge | external | One-time challenger bind + self register/init |
| `isSolved()` | Challenge | external view | External solve indicator |
| `registerLearner` | BaseChallenge | external | Learner = `tx.origin` |
| `initializeLearner` | BaseChallenge | external | Triggers `_init` once per learner |
| `solve` | BaseChallenge | external | Sets solved flag when `_verify` passes |
| `isSolved(address)` | BaseChallenge | external view | Learner solve state getter |
| `isRegistered` | BaseChallenge | external view | Learner registration getter |
| `isInitialized` | BaseChallenge | external view | Learner initialization getter |
| `problemName` | WraithSwitchyard | public pure | Constant problem name |
| `problemHash` | WraithSwitchyard | public pure | Constant problem hash |
| `targetAddress` | WraithSwitchyard | external view | Returns challenge address |
| `components` | WraithSwitchyard | external view | Returns learner component tuple |
| `deploy` | WraithFactory | external | Deploys clone graph + bundle |
| `components` | WraithBundle | external view | Bundle component tuple |
| `routeAnchor` | WraithBundle | external view | Aggregate verifier anchor |
| `initialize` | WraithKernel | external | Initializes route/seed/helper |
| `bindModules` | WraithKernel | external | One-time module bind |
| `auditCall` | WraithKernel | external | Kernel stage 1 |
| `guardStatic` | WraithKernel | external | Kernel stage 2 |
| `pulseDelegate` | WraithKernel | external | Kernel stage 3 |
| `settleKernel` | WraithKernel | external | Kernel stage 4 |
| `stateKey` | WraithKernel | public view | Slot-backed key read |
| `cacheNote` | WraithKernelHelper | external | Helper writable function |
| `probe` | WraithKernelHelper | external view | Helper read function |
| `commitFrame` | WraithKernelHelper | external | Delegatecall write target |
| `initialize` | WraithSurvey | external | Survey init |
| `candidateAt` | WraithSurvey | external view | Candidate read |
| `dispatchComplete` | WraithSurvey | public view | `dispatchMask == 0x07` |
| `survey` | WraithSurvey | external | Slot profiling |
| `sealSurvey` | WraithSurvey | external | Survey commitment |
| `stageSilent` / `commitSilent` | WraithSurvey | external | Dispatch op-0 |
| `stagePrecompile` / `commitPrecompile` | WraithSurvey | external | Dispatch op-1 |
| `stageLive` / `commitLive` | WraithSurvey | external | Dispatch op-2 |
| `settle` | WraithLiveTarget | external pure | Live target word computation |
| `initialize` | WraithContextLogic | external | Logic context init |
| `stageContext` / `bindContext` / `armContext` / `writeContext` | WraithContextLogic | external | Direct/delegate shared stage handlers |
| `initialize` | WraithContextProxy | external | Proxy context init |
| `mirrorStage` / `mirrorBind` / `mirrorArm` / `mirrorWrite` | WraithContextProxy | external | Delegate wrappers |
| `initialize` | WraithGate | external | Gate init |
| `openWindow` | WraithGate | external | Opens window and probes finalize failure |
| `bindCourier` | WraithGate | external | Binds predicted courier |
| `stageCursor` | WraithGate | external | Sets staged cursor |
| `finalizeWindow` | WraithGate | external | Constructor-time courier validation |
| `sealWindow` | WraithGate | external | Final gate seal |

## Scenario Candidates

### S-01 (Pattern 01: Actor -> Entity -> Asset)

Due to route checks allowing any contract caller while trusting `tx.origin` as learner identity, an unauthorized attacker-controlled contract can act on `WraithKernel` via `auditCall(...)` and impact final completion asset `solvedByLearner`.

- EntryPoint: `WraithKernel.auditCall(bytes32,bytes32)` (`source/WraithKernel.sol:53`)
- Evidence: `source/WraithRoute.sol:18-22`, `source/WraithSwitchyard.sol:60-65`, `source/BaseChallenge.sol:45-47`
- Status: Unverified

### S-02 (Pattern 02: Actor Privilege Separation Violation)

Due to missing caller ACL on `WraithKernel.bindModules(...)`, an unprivileged actor can attempt factory-equivalent privileged wiring through `bindModules(...)` and impact module trust assumptions.

- EntryPoint: `WraithKernel.bindModules(address,address,address,address)` (`source/WraithKernel.sol:44`)
- Evidence: `source/WraithKernel.sol:44-51`, `source/WraithFactory.sol:45`
- Status: Unverified (race/path feasibility to be tested)

### S-03 (Pattern 03: Forced Control Between Entities)

Due to `WraithKernel` depending on helper-mediated delegatecall state transition, an attacker can force cross-entity control from helper logic into kernel storage via `pulseDelegate(...)` and impact `stateKey`/settlement integrity.

- EntryPoint: `WraithKernel.pulseDelegate(bytes32)` (`source/WraithKernel.sol:90`)
- Evidence: `source/WraithKernel.sol:100-107`, `source/WraithKernel.sol:200-205`
- Status: Unverified

### S-04 (Pattern 04: Control / Status Conflict)

Due to status mismatch between constructor-time and runtime code-size checks, an attacker can act on gate window controls via `finalizeWindow(...)` and satisfy contradictory conditions that protect `constructorPassed/windowSealed`.

- EntryPoint: `WraithGate.finalizeWindow(bytes32,bytes32)` (`source/WraithGate.sol:125`)
- Evidence: `source/WraithGate.sol:128-142`, `source/WraithGate.sol:167-171`
- Status: Unverified (appears intended puzzle path)

### S-05 (Pattern 05: Trust Boundary Crossing)

Due to trust-boundary crossing through `tx.origin`-centric authorization, an attacker-controlled intermediary contract can operate learner-scoped flows via `register()` and routed module calls, impacting protected learner completion state.

- EntryPoint: `Challenge.register()` (`source/Challenge.sol:9`) and routed stage calls guarded by `learnerRouteOnly`
- Evidence: `source/BaseChallenge.sol:21-43`, `source/WraithRoute.sol:18-22`, `source/WraithContext.sol:232-236`, `source/WraithGate.sol:126`
- Status: Unverified

## Quarantine

### Q-01 - External factory self-service deployments

- Issue: `WraithFactory.deploy(...)` is externally callable and allows arbitrary module graph instantiation.
- Reason for quarantine: no direct entrypoint found to write those externally deployed addresses into `WraithSwitchyard` learner mappings.
- Evidence: `source/WraithFactory.sol:26-48`, `source/WraithSwitchyard.sol:51-58`
- Revisit if: a mapping write primitive or mapping confusion path is identified in later static/dynamic phases.
