# Initial Observations: upside-4-wraith-switchyard

## Scope and Read Order

- Applied read order (`skills/threat-modeling/SKILL.md`):
- `source/Challenge.sol`, `source/IChallenge.sol`, `source/BaseChallenge.sol`
- `source/WraithSwitchyard.sol` (main orchestrator)
- `source/WraithInterfaces.sol`
- `source/WraithFactory.sol`, `source/WraithBundle.sol`
- `source/WraithKernel.sol`, `source/WraithSurvey.sol`, `source/WraithContext.sol`, `source/WraithGate.sol`
- `source/WraithRoute.sol`, `source/WraithClones.sol`
- `README.md`

## Success Condition

- Final check is `Challenge.isSolved()`: `challenger != address(0) && solvedByLearner[challenger]`.
- Evidence: `source/Challenge.sol:17-19`
- `challenger` is latched once by `register()` using `tx.origin`.
- Evidence: `source/Challenge.sol:9-15`
- `solvedByLearner[learner]` only flips in `BaseChallenge.solve()` when `_verify(learner, seedByLearner[learner])` is true.
- Evidence: `source/BaseChallenge.sol:40-50`
- Challenge-specific `_verify` condition is `WraithBundle(bundle).routeAnchor(learner) != bytes32(0)` plus non-zero component addresses.
- Evidence: `source/WraithSwitchyard.sol:60-74`, `source/WraithBundle.sol:43-59`

## Contract Roles and System Map

- `Challenge`
- One-shot participant registration and challenger binding.
- Internal self-calls `registerLearner()` and `initializeLearner()`.
- Evidence: `source/Challenge.sol:9-15`

- `BaseChallenge`
- Learner lifecycle backend: register -> initialize -> solve.
- Learner identity is always `tx.origin`.
- Evidence: `source/BaseChallenge.sol:21-43`

- `WraithSwitchyard`
- Per-learner registry for `bundle/kernel/survey/logic/proxy/gate/targetValue`.
- Delegates deployment to `WraithFactory.deploy(...)`.
- Evidence: `source/WraithSwitchyard.sol:14-20`, `source/WraithSwitchyard.sol:46-58`

- `WraithFactory`
- Deploys implementation contracts once, clones per learner, initializes modules, and binds kernel modules.
- Evidence: `source/WraithFactory.sol:18-24`, `source/WraithFactory.sol:26-48`

- `WraithKernel`
- Stage machine: `auditCall -> guardStatic -> pulseDelegate -> settleKernel`.
- First valid contract caller becomes fixed `operator`.
- Evidence: `source/WraithKernel.sol:53-156`, `source/WraithKernel.sol:172-183`

- `WraithSurvey`
- Probes 3 candidate types (silent EOA-like / precompile / live target), seals, then commits 3 staged operations.
- Evidence: `source/WraithSurvey.sol:41-72`, `source/WraithSurvey.sol:82-118`, `source/WraithSurvey.sol:120-248`

- `WraithContextLogic` + `WraithContextProxy`
- Shared staged context write flow over direct path and delegate path.
- Verification expects both paths to be completed.
- Evidence: `source/WraithContext.sol:55-230`, `source/WraithContext.sol:259-303`, `source/WraithBundle.sol:183-187`

- `WraithGate`
- Window flow: `openWindow -> bindCourier -> stageCursor -> finalizeWindow -> sealWindow`.
- `finalizeWindow` demands caller with `code.length == 0` and exact `courier` address.
- Evidence: `source/WraithGate.sol:38-164`

- `WraithBundle`
- Read-only aggregate verifier; any failed sub-check returns zero anchor.
- Evidence: `source/WraithBundle.sol:43-59`, `source/WraithBundle.sol:61-224`

## Key Trust Boundaries

- Route-level auth relies on `tx.origin == learner` and requires non-EOA contract caller.
- Evidence: `source/WraithRoute.sol:18-22`
- Context and gate also enforce `tx.origin`-based ownership checks.
- Evidence: `source/WraithContext.sol:232-236`, `source/WraithGate.sol:126`
- Cross-module integrity is hash-linked through digest/memo chains.
- Evidence: `source/WraithKernel.sol:127-139`, `source/WraithSurvey.sol:178-189`, `source/WraithContext.sol:103-112`, `source/WraithGate.sol:81-93`

## Initial Hypotheses (Unverified)

1. Single-orchestrator contract execution is likely required.
- Why: `operator` and `stagedSender` pinning across multiple stages can break when caller identity changes.
- Evidence: `source/WraithKernel.sol:172-183`, `source/WraithSurvey.sol:285-296`, `source/WraithContext.sol:99-100`

2. Courier step likely requires deterministic constructor-time invocation.
- Why: `finalizeWindow` needs `msg.sender.code.length == 0`, while `sealWindow` later requires `courier.code.length > 0` and `entrySize == 0`.
- Evidence: `source/WraithGate.sol:128-142`, `source/WraithGate.sol:135-136`, `source/WraithGate.sol:140`

3. `WraithKernel.bindModules` is a privilege-boundary candidate.
- Why: externally callable and only guarded by one-time `modulesBound` latch.
- Evidence: `source/WraithKernel.sol:44-51`
- Caveat: factory binds modules in deployment transaction, so exploitability is race/path dependent.
- Evidence: `source/WraithFactory.sol:45`
