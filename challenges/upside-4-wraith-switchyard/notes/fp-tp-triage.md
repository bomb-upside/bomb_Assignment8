# FP / TP Triage: upside-4-wraith-switchyard

## Scope and Constraint

- This triage is based on **only**:
- `notes/threat-model-scenarios.md`
- `notes/static-findings.md`
- No dynamic test evidence is used.

## Classification Table

| # | Candidate | Classification | Primary Evidence | Notes |
|---|-----------|----------------|------------------|-------|
| 1 | S-01: Actor -> Entity -> Asset via `WraithKernel.auditCall` | FP | `notes/static-findings.md` S-01 conclusion; `source/WraithRoute.sol:18-22` (via cited evidence) | Route requires learner-origin + contract caller; this is intended execution model, not privilege break. |
| 2 | S-02: Privilege separation on `WraithKernel.bindModules` | FP | `notes/static-findings.md` S-02 + D-01; `source/WraithFactory.sol:45`, `source/WraithKernel.sol:44-51` | No attacker-interruptible path shown before factory sets `modulesBound=true`; post-init overwrite blocked. |
| 3 | S-03: Forced control via kernel helper `delegatecall` | FP | `notes/static-findings.md` S-03 + D-02; `source/WraithKernel.sol:99-107`, `source/WraithKernel.sol:37-42` | Helper is fixed once and immediate state-key equality check reverts on mismatch. |
| 4 | S-04: Control/Status conflict in `finalizeWindow` | TP | `notes/static-findings.md` S-04; `source/WraithGate.sol:125-142`, `source/WraithGate.sol:167-171`; `notes/threat-model-scenarios.md` S-04 | Constructor-time `code.length==0` satisfaction is explicitly realizable and is required to pass gate state toward solve path. |
| 5 | S-05: Trust boundary crossing via `tx.origin` | Inconclusive | `notes/static-findings.md` S-05 conclusion; `source/BaseChallenge.sol:21-43`, `source/WraithRoute.sol:18-22` | Design risk is clear, but exploit path that yields unauthorized solve/asset takeover is not proven from static notes alone. |
| 6 | A-01: Challenger slot griefing (`register()` first-caller lock) | Inconclusive | `notes/static-findings.md` A-01; `source/Challenge.sol:9-12` | DoS-like behavior exists, but impact on challenge objective depends on deployment model (single-user vs public shared). |

## TP Details

### S-04 — `finalizeWindow` Constructor-Phase Bypass (TP)

- Entry point: `WraithGate.finalizeWindow(bytes32 seal, bytes32 cursor)`
- Static proof (airtight within provided evidence):
1. `finalizeWindow` requires `msg.sender.code.length == 0`.
2. `WraithCourier` constructor directly calls `WraithGate(gate).finalizeWindow(...)`.
3. During constructor execution, caller code length is zero, satisfying the gate check.
4. `sealWindow` later requires `constructorPassed` and runtime code presence (`courier.code.length > 0`), so this constructor-phase transition is not optional but required.
- Impact:
- Sets `constructorPassed = true` with `entrySize = 0`, enabling `sealWindow` progression.
- This directly contributes to `_gateSpan/_gateSeal` requirements used by `WraithBundle.routeAnchor(...)` and then `_verify()` in solve path.
- isSolved contribution path:
- `finalizeWindow` success -> `sealWindow` possible -> gate checks pass in bundle -> `routeAnchor != 0` -> `_verify == true` -> `solvedByLearner = true`.

## FP Details

### S-01 — Kernel Entry as Vulnerability (FP)

- Blocking reason: scenario describes an intended callable route, not an authorization bypass.
- Evidence: `learnerRouteOnly` explicitly defines this trust model (`tx.origin == learner` and contract caller required), and static notes classify it as reachable intended path.

### S-02 — `bindModules` Takeover (FP)

- Blocking reason: one-time latch is consumed by factory in deployment sequence, then function is permanently blocked by `ModulesAlreadyBound()`.
- Evidence: `notes/static-findings.md` S-02 + D-01.

### S-03 — Delegatecall State Corruption (FP)

- Blocking reason: helper pointer is fixed at init and post-delegatecall state key equality is strictly verified; arbitrary mutation path not shown.
- Evidence: `notes/static-findings.md` S-03 + D-02.

## Inconclusive

### S-05 — `tx.origin` Trust Boundary Risk

- Blocking question: Can attacker-controlled intermediate contracts convert this design smell into an unauthorized solved-state transition (or equivalent protected-state violation) without attacker owning learner origin?
- Next step: Construct symbolic call-chain proof or dynamic PoC where victim-origin tx causes attacker-beneficial state transition.
- Priority: Medium

### A-01 — Challenger Slot Griefing

- Blocking question: Is the challenge instance shared across multiple users in a way that makes first-caller lock a practical exploit?
- Next step: Validate deployment model/instance isolation assumptions.
- Priority: Low

## Exploit Strategy Decision (Static-Only)

- Single-TP candidate: **S-04** (constructor-phase gate transition).
- Chaining decision: likely needs chaining with non-vulnerability stage-satisfaction steps, because `isSolved()` depends on full multi-module route completion, not S-04 alone.
- Recommended next phase focus:
- Treat S-04 as confirmed TP primitive.
- Treat S-05/A-01 as unresolved context risks.
