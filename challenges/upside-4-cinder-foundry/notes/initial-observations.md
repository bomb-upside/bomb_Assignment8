# Initial Observations: upside-4-cinder-foundry

## File Structure
- `source/Challenge.sol`
  - User-facing harness. `register()` can run once, stores the first `tx.origin` as `challenger`, then calls `registerLearner()` and `initializeLearner()`.
  - Evidence: `Challenge.sol:9-15`.
- `source/BaseChallenge.sol`
  - Shared lifecycle layer keyed by `tx.origin`: registration, initialization, seed generation, `solve()` bookkeeping.
  - Evidence: `BaseChallenge.sol:21-50`, `BaseChallenge.sol:65-70`.
- `source/CinderFoundry.sol`
  - Challenge root. Deploys learner-specific modules via `CinderFactory` and verifies using `CinderBundle.routeAnchor(learner)`.
  - Evidence: `CinderFoundry.sol:19-21`, `CinderFoundry.sol:35-48`.
- `source/CinderFactory.sol` + `source/CinderForgeHelper.sol`
  - Factory stack that deploys `CinderEnvelope`, `CinderProgram`, `CinderReservation`, then binds peers and deploys `CinderBundle`.
  - Evidence: `CinderFactory.sol:21-41`, `CinderForgeHelper.sol:8-23`.
- `source/CinderRoute.sol`
  - Shared route gate: requires `tx.origin == learner`; requires caller to be a contract; first valid caller is latched as `operator`.
  - Evidence: `CinderRoute.sol:16-28`.
- `source/CinderEnvelope.sol`
  - Artifact path state machine: survey -> stage -> deploy -> review -> sample -> consolidate.
  - Evidence: `CinderEnvelope.sol:47-180`.
- `source/CinderProgram.sol`
  - Runtime path state machine: survey -> stage -> deploy -> observe -> mirror -> finalize; includes runtime opcode whitelist scanner.
  - Evidence: `CinderProgram.sol:49-173`, `CinderProgram.sol:175-205`.
- `source/CinderReservation.sol`
  - CREATE2 reservation path: survey -> stage prediction -> confirm -> deploy -> review -> finalize.
  - Evidence: `CinderReservation.sol:52-199`, `CinderReservation.sol:201-210`.
- `source/CinderBundle.sol`
  - Read-only aggregate verifier combining participant consistency, module progress, and cross-module coupling checks.
  - Evidence: `CinderBundle.sol:23-54`, `CinderBundle.sol:62-200`.
- `source/CinderInterfaces.sol`, `source/IChallenge.sol`
  - Interfaces exposing verifier-facing module state and generic challenge APIs.
  - Evidence: `CinderInterfaces.sol:4-63`, `IChallenge.sol:4-13`.

## Success Condition
- `Challenge.isSolved()` is true only when a challenger has been set and `solvedByLearner[challenger]` is true.
  - Evidence: `Challenge.sol:17-18`.
- `solvedByLearner[learner]` is set only by `BaseChallenge.solve()` and only if `_verify(learner, seed)` returns true.
  - Evidence: `BaseChallenge.sol:40-47`.
- In this challenge, `_verify()` succeeds only if learner component addresses exist and `CinderBundle(bundle).routeAnchor(learner) != 0`.
  - Evidence: `CinderFoundry.sol:43-54`.
- `CinderBundle.routeAnchor()` returns nonzero only when all entry/participant/module/coupling anchors pass strict checks across Envelope, Program, and Reservation states.
  - Evidence: `CinderBundle.sol:23-54`, `CinderBundle.sol:76-200`.

## Initial Hypotheses
- The intended solve path requires an attacker-controlled contract, not a direct EOA call, because progression functions use `learnerOriginOnly` and `_bindOperator()` which rejects `msg.sender == tx.origin` and EOAs.
  - Evidence: `CinderRoute.sol:16-28`; used by major entrypoints in `CinderEnvelope.sol:47-180`, `CinderProgram.sol:49-173`, `CinderReservation.sol:52-199`.
- The challenge appears to be deterministic state choreography, not asset theft: no ETH/token accounting exists in verify path, only state predicates and hashes.
  - Evidence: `CinderFoundry.sol:43-48`, `CinderBundle.sol:76-200`.
- Memo/ticket/receipt checks are strict but derivable from on-chain readable state plus caller-controlled inputs; no signatures or hidden secrets are present in source.
  - Evidence: representative checks in `CinderEnvelope.sol:61-69`, `81-83`, `101-113`; `CinderProgram.sol:63-71`, `84-87`, `106-114`; `CinderReservation.sol:74-87`, `100-101`, `117-119`.
- `bindPeers()` in module contracts has no caller authorization; safety relies on one-time binding and factory doing binding immediately during deployment transaction.
  - Evidence: `CinderEnvelope.sol:41-45`, `CinderProgram.sol:43-47`, `CinderReservation.sol:46-50`, `CinderFactory.sol:30-33`.

## Skill / Method Notes
- `AGENTS.md` requirements were followed for Phase 1 outputs and read-only handling of `source/`.
- `skills/threat-modeling/SKILL.md` was used as the template for reading order, 6-axis model, attack-surface listing, and scenario generation.

## Reachable Entry Points
- Harness / lifecycle
  - `Challenge.register()` (`Challenge.sol:9-15`)
  - `Challenge.isSolved()` (`Challenge.sol:17-18`)
  - `BaseChallenge.registerLearner()` (`BaseChallenge.sol:21-24`)
  - `BaseChallenge.initializeLearner()` (`BaseChallenge.sol:26-38`)
  - `BaseChallenge.solve()` (`BaseChallenge.sol:40-51`)
- Challenge root / verifier
  - `CinderFoundry.targetAddress()` (`CinderFoundry.sol:31-33`)
  - `CinderBundle.components()` (`CinderBundle.sol:19-21`)
  - `CinderBundle.routeAnchor(address)` (`CinderBundle.sol:23-54`)
- Envelope route
  - `CinderEnvelope.bindPeers()` (`CinderEnvelope.sol:41-45`)
  - `CinderEnvelope.surveyArtifact()` (`CinderEnvelope.sol:47-54`)
  - `CinderEnvelope.stageCreation()` (`CinderEnvelope.sol:56-74`)
  - `CinderEnvelope.deployArtifact()` (`CinderEnvelope.sol:76-94`)
  - `CinderEnvelope.armReview()` (`CinderEnvelope.sol:96-117`)
  - `CinderEnvelope.samplePrimary()` (`CinderEnvelope.sol:119-134`)
  - `CinderEnvelope.sampleMirror()` (`CinderEnvelope.sol:136-151`)
  - `CinderEnvelope.consolidateEnvelope()` (`CinderEnvelope.sol:153-180`)
- Program route
  - `CinderProgram.bindPeers()` (`CinderProgram.sol:43-47`)
  - `CinderProgram.surveyProgram()` (`CinderProgram.sol:49-56`)
  - `CinderProgram.stageRuntime()` (`CinderProgram.sol:58-76`)
  - `CinderProgram.deployRuntime()` (`CinderProgram.sol:78-99`)
  - `CinderProgram.openObservation()` (`CinderProgram.sol:101-126`)
  - `CinderProgram.captureMirror()` (`CinderProgram.sol:128-143`)
  - `CinderProgram.finalizeProgram()` (`CinderProgram.sol:145-173`)
- Reservation route
  - `CinderReservation.bindPeers()` (`CinderReservation.sol:46-50`)
  - `CinderReservation.surveyManifest()` (`CinderReservation.sol:52-59`)
  - `CinderReservation.stageReservation()` (`CinderReservation.sol:61-94`)
  - `CinderReservation.confirmPrediction()` (`CinderReservation.sol:96-109`)
  - `CinderReservation.deployReserved()` (`CinderReservation.sol:111-130`)
  - `CinderReservation.reviewPrimary()` (`CinderReservation.sol:132-152`)
  - `CinderReservation.reviewMirror()` (`CinderReservation.sol:154-169`)
  - `CinderReservation.finalizeReservation()` (`CinderReservation.sol:171-199`)
- Factory helper surfaces (externally callable)
  - `CinderFactory.deploy()` (`CinderFactory.sol:21-41`)
  - `CinderEnvelopeForge.create()` (`CinderForgeHelper.sol:9-11`)
  - `CinderProgramForge.create()` (`CinderForgeHelper.sol:15-17`)
  - `CinderReservationForge.create()` (`CinderForgeHelper.sol:21-23`)
