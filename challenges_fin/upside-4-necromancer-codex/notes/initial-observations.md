# Initial Observations: upside-4-necromancer

## Scope and Method
- Read order followed per skill guide:
  `IChallenge.sol` -> `Challenge.sol` -> `BaseChallenge.sol` -> `Necromancer.sol` -> `NecromancerInterfaces.sol` -> `NecromancerVault/Packed/Archive/Desk/Route/Bundle/Clones`.
- `source/` treated as read-only.
- Goal-first reading: solved condition traced from `Challenge.isSolved()` to `BaseChallenge.solve()` to `Necromancer._verify()`.

## Contract Roles
- `Challenge`: one-time challenger registration wrapper + final boolean check.
  - Evidence: `source/Challenge.sol:9-19`
- `BaseChallenge`: learner lifecycle (`registerLearner`, `initializeLearner`, `solve`) keyed by `tx.origin`.
  - Evidence: `source/BaseChallenge.sol:21-51`
- `Necromancer`: deploys/wires 4 per-learner components and verifies by `desk.closureNote(learner)`.
  - Evidence: `source/Necromancer.sol:36-62`
- `NecromancerRoute`: shared gate requiring initialized route, `tx.origin == learner`, and caller must be a contract.
  - Evidence: `source/NecromancerRoute.sol:12-23`
- `NecromancerVault`: 3-stage observation (`observeRoot`, `observeLedger`, `sealObservation`).
  - Evidence: `source/NecromancerVault.sol:44-93`
- `NecromancerPacked`: pivot/target staging+commit flow with witness/ticket checks.
  - Evidence: `source/NecromancerPacked.sol:58-150`
- `NecromancerArchive`: survey -> archive -> rehydrate -> synchronize state machine.
  - Evidence: `source/NecromancerArchive.sol:57-179`
- `NecromancerDesk`: review/bridge/lane/sync/settle terminal pipeline and `closureNote`.
  - Evidence: `source/NecromancerDesk.sol:65-192`
- `NecromancerBundle`: optional aggregate verifier-like helper (`routeAnchor`), not referenced by `Necromancer._verify`.
  - Evidence: `source/NecromancerBundle.sol:32-46`, `source/Necromancer.sol:58-62`
- `NecromancerClones`: minimal proxy clone library present but no caller in this challenge source.
  - Evidence: `source/NecromancerClones.sol:4-21`

## Success Condition
- User-facing solve check:
  `challenger != 0 && solvedByLearner[challenger] == true`.
  - Evidence: `source/Challenge.sol:17-19`
- `challenger` is set once at `register()` and bound to `tx.origin`.
  - Evidence: `source/Challenge.sol:10-12`
- `solvedByLearner` can become true only via `BaseChallenge.solve()` when `_verify` returns true.
  - Evidence: `source/BaseChallenge.sol:40-47`
- In this challenge, `_verify` requires valid component addresses and non-zero `desk.closureNote(learner)`.
  - Evidence: `source/Necromancer.sol:58-62`

## High-Value Assets (Phase 1 view)
- `solvedByLearner[learner]` and `Challenge.isSolved()`.
  - Evidence: `source/BaseChallenge.sol:11,45-50`, `source/Challenge.sol:17-19`
- Desk operator invariants: `displayOperator`, `_activeOperator`, `bridgeActor`.
  - Evidence: `source/NecromancerDesk.sol:18-20,54-57,153-177`
- Stage digests/tickets that gate progression.
  - Evidence:
    - Vault: `source/NecromancerVault.sol:22-25,44-93`
    - Packed: `source/NecromancerPacked.sol:22-25,58-150`
    - Archive: `source/NecromancerArchive.sol:32-38,57-179`
    - Desk: `source/NecromancerDesk.sol:27-32,65-171`

## Initial Hypotheses (Unverified)
- H-01: `syncDesk` fixed-slot write (`sstore(6, caller())`) may rewrite `_activeOperator`, enabling attacker-controlled contract to satisfy `onlyActiveOperator`.
  - Evidence: `source/NecromancerDesk.sol:19,144-146,153`
- H-02: If H-01 is true, same actor can become both `bridgeActor` and active operator, potentially bypassing intended operator separation.
  - Evidence: `source/NecromancerDesk.sol:148-151,153-171,176-177`
- H-03: Heavy `tx.origin` identity coupling may allow delegated/proxy call paths to execute privileged lifecycle actions for learner-origin sessions.
  - Evidence: `source/Challenge.sol:11`, `source/BaseChallenge.sol:22,27,41`, `source/NecromancerRoute.sol:20-21`

## Uncertainties / Open Questions
- Q-01: Confirm full storage layout of `NecromancerDesk` to prove slot `6` maps to `_activeOperator` in deployed bytecode.
- Q-02: Verify whether every required witness/receipt can be deterministically reconstructed by attacker helper contract using exposed state.
- Q-03: Check if any StageRequired guard can be bypassed by ticket reuse, stale digest reuse, or cross-component ordering edge cases.
