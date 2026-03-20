# Initial Observations: upside-4-dirge-semantics

## File Structure
- `source/Challenge.sol`
  - User-facing harness. Exposes `register()` and challenge-local `isSolved()`. First caller becomes the sole tracked `challenger` and is auto-registered / auto-initialized through inherited base functions.
- `source/BaseChallenge.sol`
  - Generic framework layer. Tracks learner registration, initialization, seed derivation, and final `solve()` marking keyed by `tx.origin`.
- `source/DirgeSemantics.sol`
  - Challenge root. Deploys a `DirgeFactory`, initializes learner-specific component addresses, and verifies success through `DirgeBundle.routeAnchor(learner) != 0`.
- `source/DirgeFactory.sol`
  - Deploys one `DirgeArithmetic`, one `DirgeRevert`, one `DirgeProbe`, and one `DirgeBundle` per learner.
- `source/DirgeArithmetic.sol`
  - Arithmetic/state-machine module. Produces latches, notes, counters, and overflow-related state needed by final verification.
- `source/DirgeRevert.sol`
  - Revert/exception-state module. Observes panic/custom error semantics from `DirgeProbe` and records a second set of note/state flags.
- `source/DirgeBundle.sol`
  - Read-only verifier bundle. Aggregates all state predicates from the arithmetic and revert modules into a single nonzero `routeAnchor`.
- `source/DirgeRoute.sol`
  - Shared route gate. Requires `tx.origin == learner` and also requires `msg.sender` to be a contract distinct from `tx.origin`.
- `source/DirgeProbe.sol`
  - Minimal probe contract with one overflowing arithmetic path and one custom-error path.
- `source/DirgeInterfaces.sol`, `source/IChallenge.sol`
  - Interfaces exposing the verifier-facing state and generic challenge methods.

## Success Condition
- `Challenge.isSolved()` returns true only when:
  - `challenger != address(0)`, and
  - `solvedByLearner[challenger]` is true
  - Evidence: `Challenge.sol:9-18`.
- `solvedByLearner[learner]` is set only by `BaseChallenge.solve()` after `_verify(learner, seedByLearner[learner])` returns true.
  - Evidence: `BaseChallenge.sol:40-50`.
- `DirgeSemantics._verify()` returns true only if:
  - a learner bundle exists,
  - all learner component addresses exist, and
  - `DirgeBundle(bundle).routeAnchor(learner) != bytes32(0)`
  - Evidence: `DirgeSemantics.sol:43-53`.
- `DirgeBundle.routeAnchor()` returns nonzero only if all of the following are simultaneously true:
  - the arithmetic module recorded a contract `conductor`,
  - learner/origin linkage matches across arithmetic and revert modules,
  - arithmetic-side latches, notes, overflow state, and crown flags are all set,
  - revert-side notes, panic/custom-error observations, and hush flags are all set,
  - coupling checks between the two modules and the probe hold
  - Evidence: `DirgeBundle.sol:23-43`, `DirgeBundle.sol:46-141`.

## Initial Hypotheses
- The intended solver almost certainly needs an attacker-controlled contract, not just an EOA, because every meaningful arithmetic/revert progression function is guarded by `learnerRouteOnly`, which rejects `msg.sender == tx.origin` and rejects callers with no code.
  - Evidence: `DirgeRoute.sol:18-23`.
- The challenge appears more like a semantic orchestration puzzle than a balance-drain puzzle. There are no token balances or ETH flows; the battleground is state convergence across two modules plus one verifier bundle.
  - Evidence: `DirgeBundle.sol:62-141`, `DirgeSemantics.sol:43-47`.
- All meaningful clue/memo values are deterministically derivable from on-chain readable state plus caller addresses. No secret or signature material appears in Phase 1 source.
  - Evidence: `DirgeArithmetic.sol:54-57`, `64-66`, `78-80`, `92-94`, `111-113`, `143-155`; `DirgeRevert.sol:54-56`, `73-75`, `86-89`, `101-103`, `120-123`, `143-145`, `155-157`.
- The most important status transition is deliberate overflow in `DirgeArithmetic.ringAsh()`. Final verification requires `ashTurns() > 0`, which can happen only if unchecked addition wraps.
  - Evidence: `DirgeArithmetic.sol:115-126`; `DirgeBundle.sol:69-85`.
- `tx.origin` is used as the learner identity throughout registration, initialization, solving, and route gating. That creates a persistent “EOA origin + contract sender” trust split that is likely central to the intended attack path.
  - Evidence: `Challenge.sol:9-14`; `BaseChallenge.sol:21-27`, `40-42`; `DirgeRoute.sol:18-23`.

## Skill / Method Notes
- `AGENTS.md` was read and applied as the governing workflow.
- The user requested `skills/skill-1-threat-modeling/SKILL.md`, but that exact path does not exist in this repository.
- The available local equivalent is `skills/threat-modeling/SKILL.md`, and its Phase 1 process was used as the analysis template.

## Reachable Entry Points
- Harness / lifecycle:
  - `Challenge.register()` (`Challenge.sol:9-15`)
  - `Challenge.isSolved()` (`Challenge.sol:17-18`)
  - `BaseChallenge.registerLearner()` (`BaseChallenge.sol:21-24`)
  - `BaseChallenge.initializeLearner()` (`BaseChallenge.sol:26-38`)
  - `BaseChallenge.solve()` (`BaseChallenge.sol:40-50`)
- Discovery / verifier:
  - `DirgeSemantics.targetAddress()` (`DirgeSemantics.sol:31-33`)
  - `DirgeBundle.relics()` (`DirgeBundle.sol:19-20`)
  - `DirgeBundle.routeAnchor(address)` (`DirgeBundle.sol:23-43`)
- Arithmetic progression:
  - `DirgeArithmetic.initialize()` (`DirgeArithmetic.sol:39-43`)
  - `DirgeArithmetic.inviteChoir()` (`DirgeArithmetic.sol:45-48`)
  - `DirgeArithmetic.hum()` (`DirgeArithmetic.sol:50-58`)
  - `DirgeArithmetic.laceEmber()` (`DirgeArithmetic.sol:60-72`)
  - `DirgeArithmetic.laceAsh()` (`DirgeArithmetic.sol:74-86`)
  - `DirgeArithmetic.ringEmber()` (`DirgeArithmetic.sol:88-105`)
  - `DirgeArithmetic.ringAsh()` (`DirgeArithmetic.sol:107-132`)
  - `DirgeArithmetic.crownEmber()` (`DirgeArithmetic.sol:134-159`)
- Revert progression:
  - `DirgeRevert.initialize()` (`DirgeRevert.sol:41-45`)
  - `DirgeRevert.sipBrass()` (`DirgeRevert.sol:47-62`)
  - `DirgeRevert.sipVelvet()` (`DirgeRevert.sol:64-80`)
  - `DirgeRevert.braidStatic()` (`DirgeRevert.sol:82-94`)
  - `DirgeRevert.echoBrass()` (`DirgeRevert.sol:96-111`)
  - `DirgeRevert.echoVelvet()` (`DirgeRevert.sol:113-129`)
  - `DirgeRevert.weighVerse()` (`DirgeRevert.sol:131-149`)
  - `DirgeRevert.hushVerse()` (`DirgeRevert.sol:151-160`)
- Probe:
  - `DirgeProbe.triggerPanic()` (`DirgeProbe.sol:7-8`)
  - `DirgeProbe.triggerCustom()` (`DirgeProbe.sol:11-12`)
