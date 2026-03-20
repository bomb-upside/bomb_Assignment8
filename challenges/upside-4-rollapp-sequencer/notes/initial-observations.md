# Initial Observations: upside-4-rollapp-sequencer

## Scope And Read Order
1. Success condition and setup contract: `source/ChallengeApp.sol`
2. Main execution contract: `source/RollApp.sol`
3. Supporting contracts: `source/Sequencer.sol`, `source/StateStorage.sol`
4. Interfaces: `source/Interface/*.sol`
5. Challenge README: `README.md`

## File Structure
- `source/ChallengeApp.sol`
  - Challenge harness and verifier logic.
  - Deploys `StateStorage`, `Sequencer`, and `RollApp` in constructor, wires them together (`ChallengeApp.sol:66-76`).
  - Contains registration, manifest-binding flow, route-window flow, and stage-completion callbacks.
- `source/RollApp.sol`
  - Handles state commitment submission (`handleState`), proof-based state updates (`updateState`), and state execution (`execState`) (`RollApp.sol:32-95`).
- `source/Sequencer.sol`
  - Validates and compresses state, and sets commitments/root in storage.
  - Owner-gated admin functions (`setStateCommitments`, `setMerkleProofRoot`, `setRollApp`) (`Sequencer.sol:72-99`, `Sequencer.sol:131-136`).
- `source/StateStorage.sol`
  - Stores per-`tx.origin` nonce/commitments/root and exposes setters for authorized callers (`StateStorage.sol:19-22`, `StateStorage.sol:60-83`).
- `source/Interface/*.sol`
  - Interface definitions for cross-contract interactions.

## Success Condition
- `isSolved()` returns `_rollAppStatesReceived[challenger]` (`ChallengeApp.sol:211-213`).
- `_rollAppStatesReceived[player]` becomes `true` only when `_applyRouteStage` reaches `FULL_STAGE_MASK` in the final route stage (`ChallengeApp.sol:460-476`).
- `_applyRouteStage` requires strict conditions:
  - `player == challenger`
  - exact stage mask/digest/salt progression
  - full manifest and expected final anchors already committed
  (`ChallengeApp.sol:461-467`).

## Core Mechanics Observed
- Registration is one-time, EOA-only (`msg.sender == tx.origin`) and seeds 5 challenge states (`ChallengeApp.sol:61-64`, `ChallengeApp.sol:215-226`, `ChallengeApp.sol:355-369`).
- Manifest flow is a 5-step ordered sequence:
  - `bindPrimeManifest` -> `bindCacheManifest` -> `bindArmManifest` -> `bindRevealManifest` -> `sealRouteManifest`
  (`ChallengeApp.sol:95-147`).
- Route window flow is ordered:
  - `stageRouteWindow` -> `sealRouteWindow`
  (`ChallengeApp.sol:149-175`).
- RollApp callback stages are only callable by `rollApp_`:
  - `primeRollAppData`, `cacheRollAppData`, `armRollAppData`, `revealRollAppData`, `recvRollAppData`
  (`ChallengeApp.sol:177-205`, `ChallengeApp.sol:228-233`).
- `RollApp` and `Sequencer` rely on `tx.origin` for learner/submitter scoping:
  - `RollApp.handleState`, `execState`, `_verifyProof`, `getCommitments` (`RollApp.sol:39`, `RollApp.sol:48`, `RollApp.sol:80`, `RollApp.sol:98`)
  - `Sequencer.validateState` submitter check (`Sequencer.sol:55-57`)
  - `StateStorage` read/write keys (`StateStorage.sol:45`, `StateStorage.sol:49`, `StateStorage.sol:57`, `StateStorage.sol:61`, `StateStorage.sol:67`, `StateStorage.sol:72`)

## Initial Hypotheses (Unverified)
- H-01: Broad `tx.origin` coupling across ChallengeApp/RollApp/Sequencer/StateStorage may allow identity confusion through intermediate contracts, even though `register()` itself blocks contract callers.
- H-02: `StateStorage.initialize` is not one-time locked for owner; owner can reinitialize after first setup (`StateStorage.sol:35-42`). Need to verify whether this is reachable/impactful in challenge context.
- H-03: Merkle proof route may be bypassed via challenge-provided seeded commitments/root, since `_seedChallengeState` preloads commitments/root for challenger (`ChallengeApp.sol:355-369`). Need to verify if direct `updateState+execState` can drive stage callbacks without full intended ceremony.
- H-04: `getProof()` is intentionally disabled (`ChallengeApp.sol:245-253`), so valid proofs must come from external reconstruction; this may create puzzle-specific shortcut opportunities via alternative route (`handleState`) instead of `updateState`.

## Explicit Unknowns / Follow-up
- U-01: Whether `handleState` path can fully replace `updateState` path for all five stage transitions.
- U-02: Whether any reachable path can desynchronize `_routeManifestAnchor` / `_routeWindowAnchor` vs expected previews.
- U-03: Whether reinitialization of `StateStorage` can be abused by attacker in realistic call graph, given authorization constraints (`StateStorage.sol:76-83`).
