# FP / TP Triage: upside-4-afterimage-transit

## Scope Constraint
- This triage is based ONLY on:
  - `notes/threat-model-scenarios.md`
  - `notes/static-findings.md`
- No dynamic test evidence is used in this document.

## Classification Table

| # | Scenario | Classification | Primary Evidence | Notes |
|---|----------|----------------|------------------|-------|
| 1 | S-01: Contract-orchestrated route completion | Inconclusive | Static finding says path to `isSolved()` is reachable but describes it as intended route | Reachability exists, but vulnerability nature is not proven from static notes alone |
| 2 | S-02: Challenger slot first-caller claim | TP | `register()` first caller sets permanent `challenger`; no owner/allowlist gate | Unauthorized first caller can seize solve-credit subject |
| 3 | S-03: Unrestricted `Factory.deploy` forced control | FP | Static dead end D-01: does not affect `AfterimageTransit` learner mappings used by `_verify` | No path from this action to solved bit |
| 4 | S-04: Unrestricted initialize/link race | FP | Static trace: deploy-time calls are same-tx atomic; re-init blocked by one-time route guard | Required race/precondition not satisfiable in documented flow |
| 5 | S-05: Sticky `usher` trust-boundary crossing | FP | Static trace: still gated by `tx.origin == learner`; cross-actor takeover blocked by operator check | Behavior is constrained orchestration, not unauthorized privilege break |
| 6 | S-06: Direct BaseChallenge lifecycle calls | FP | Static trace: direct register/init cannot bypass `Challenge.isSolved()` challenger gate | Impact does not reach final solved condition alone |
| 7 | S-07: `tasteWake` cap/revert desync | Inconclusive | Static note infers deterministic revert path from constants; no runtime confirmation provided | Potentially intended mechanism; bypass 여부 미확정 |

## TP Details

### S-02 — Challenger slot first-caller claim
- Entry point: `Challenge.register()`
- Path summary:
  1. Any EOA calls `register()` while `challenger == address(0)`.
  2. Contract stores `challenger = tx.origin`.
  3. Subsequent callers cannot reset challenger due to one-time require gate.
- Concrete impact:
  - Solve-credit subject is permanently fixed to first caller.
  - If intended user has not registered yet, unauthorized actor can preemptively own the credited identity.
- `isSolved()` linkage:
  - `Challenge.isSolved()` evaluates `solvedByLearner[challenger]`; therefore challenger identity control directly affects final success subject.

## FP Details

### S-03 — Unrestricted `Factory.deploy`
- Blocking reason: externally created module sets are not wired into `AfterimageTransit.bundleByLearner` used by `_verify`.
- Classification: FP.

### S-04 — Initialize/link race
- Blocking reason: assumed race window is not shown in static trace; initialization/linking occur in same deploy flow, and re-initialization is one-time guarded.
- Classification: FP.

### S-05 — Sticky `usher` takeover
- Blocking reason: unauthorized third-party context is blocked by `learnerRouteOnly` (`tx.origin == learner`) and sticky operator check.
- Classification: FP.

### S-06 — Direct lifecycle calls
- Blocking reason: even with direct `registerLearner/initializeLearner`, final challenge success still depends on challenger gating in `Challenge.isSolved()`.
- Classification: FP.

## Inconclusive

### S-01 — Contract-orchestrated route completion
- Blocking question: Is this a vulnerability path or simply intended solve mechanics?
- Next step: Run dedicated dynamic tests to show whether unauthorized actor gains capability beyond intended learner flow.
- Priority: Medium.

### S-07 — `tasteWake` cap/revert desync
- Blocking question: Can cap/revert assumptions be manipulated to produce unintended state progression?
- Next step: Add runtime tests around boundary `words/cap` behaviors and verify `sawCapRevert` invariants.
- Priority: Medium.

## Exploit Strategy Decision (From Current Evidence)
- Candidate TP set: S-02 only.
- Decision: Do NOT move to exploit-dev yet using only this triage, because S-02 alone does not provide a complete proven solve path in this document.
- Required before Phase 4:
  1. Dynamic confirmation for S-01 and S-07.
  2. Re-evaluate whether S-02 meaningfully improves or replaces intended solve flow.
