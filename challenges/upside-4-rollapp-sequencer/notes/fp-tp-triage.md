# FP / TP Triage: upside-4-rollapp-sequencer

## Scope
- Evidence used only from:
  - `notes/threat-model-scenarios.md`
  - `notes/static-findings.md`
- No dynamic test results used.

## Classification Table

| # | Scenario | Classification | Primary Evidence | Notes |
|---|----------|----------------|------------------|-------|
| 1 | S-01: `tx.origin`-based actor-to-asset reachability | FP | `RollApp` uses `tx.origin` (`RollApp.sol:39`, `RollApp.sol:48`, `RollApp.sol:80`), but solve-critical progression is challenger-locked (`ChallengeApp.sol:583-587`, `ChallengeApp.sol:461-463`) | Design risk exists, but static path to unauthorized solve is blocked. |
| 2 | S-02: initializer privilege separation issue (`StateStorage.initialize`) | FP | Reinitialize after init is owner-only (`StateStorage.sol:35-37`), owner is `ChallengeApp` context (`StateStorage.sol:31-33`), and constructor initializes immediately (`ChallengeApp.sol:66-71`) | Weak initializer pattern exists but attacker reachability is not shown statically. |
| 3 | S-03: forced control via `RollApp.execState` callback path | Inconclusive | Call chain is reachable (`RollApp.sol:54-58` -> `ChallengeApp.sol:177-205`), but requires valid finalized state/proof and exact stage predicates (`RollApp.sol:65-95`, `ChallengeApp.sol:460-467`) | Potentially exploitable route, but static evidence alone does not prove unauthorized completion. |
| 4 | S-04: control/status conflict bypass | FP | Stage machine has strict equality checks for mask/digest/salt/anchor with revert on mismatch (`ChallengeApp.sol:460-468`, `ChallengeApp.sol:597-599`) | No concrete static bypass primitive identified. |
| 5 | S-05: trust-boundary crossing via untrusted state/proof input | Inconclusive | External sink exists (`RollApp.sol:57-58`), but finalize/execute path is constrained by proof root and stage gates (`RollApp.sol:86`, `ChallengeApp.sol:460-467`) | Boundary crossing is real; exploitability remains unproven without runtime validation. |

## TP Details
- No TP candidates are confirmed under static-only evidence.

## FP Details

### S-01 — `tx.origin` identity confusion
- Blocking reason: challenge progression requires challenger identity, so unauthorized actor impact claim is not satisfied.
- Blocking checks:
  - `_activeManifestLearner`: `tx.origin == challenger` (`ChallengeApp.sol:583-587`)
  - `_applyRouteStage`: `player == challenger` (`ChallengeApp.sol:461-463`)

### S-02 — `StateStorage.initialize` reinitialization
- Blocking reason: post-init reinitialization is restricted to owner, and owner is not arbitrary external attacker.
- Blocking checks:
  - Owner-gated branch after init (`StateStorage.sol:35-37`)
  - Owner assignment at deployment (`StateStorage.sol:31-33`)
  - Constructor-time initialization (`ChallengeApp.sol:66-71`)

### S-04 — status/control bypass
- Blocking reason: manifest/window/stage transitions enforce exact expected state snapshots.
- Blocking checks:
  - Stage predicate enforcement + revert (`ChallengeApp.sol:460-468`)
  - Manifest mask sequencing (`ChallengeApp.sol:597-599`)

## Inconclusive

### S-03 — callback forcing through `execState`
- Blocking question: can attacker produce and finalize a state/proof set that survives all constraints and yields unauthorized solve transition?
- Next step: runtime reconstruction of challenge-seeded state/proof path in `forge test`.
- Priority: High.

### S-05 — trust boundary crossing
- Blocking question: can externally supplied state/proof bypass practical constraints (proof root + stage checks) and move solve state incorrectly?
- Next step: targeted dynamic tests around `updateState` acceptance and `execState` callback sequence.
- Priority: High.

## Current Decision
- No static-only TP is established.
- Proceeding to exploit development should wait for dynamic validation of S-03 and S-05.
