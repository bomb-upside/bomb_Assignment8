# FP / TP Triage — upside-4-necromancer

## Scope and Evidence Boundaries
- This triage uses only:
  - `notes/threat-model-scenarios.md`
  - `notes/static-findings.md`
- No dynamic test evidence is available in the provided scope.

## Classification Table (Scenario-based)

| # | Scenario | Related Static Candidate | Classification | Primary Evidence | Notes |
|---|----------|--------------------------|----------------|------------------|-------|
| 1 | S-01 Deterministic witness path to closure | #1 | FP | `static-findings.md` says path is blocked by desk invariants (`displayOperator != bridgeActor` and `_activeOperator == bridgeActor`) | Reachability to terminal `isSolved()` path is blocked |
| 2 | S-02 First-caller claimant lock | #2 | Inconclusive | `static-findings.md` marks as shared-instance DoS/griefing; no runtime context provided | Security impact depends on deployment model (shared vs per-user instance) |
| 3 | S-03 Forced control between entities | #4 | FP | `static-findings.md` says upstream progression is reachable but terminal closure is blocked by same desk invariant conflict | Cannot reach solve condition from this path |
| 4 | S-04 Control/Status conflict (`syncDesk`) | #1 | FP | `static-findings.md` shows high-confidence logic inconsistency but resulting state prevents valid closure | Bug exists, but exploit path to `isSolved()` is not established and appears blocked |
| 5 | S-05 Trust boundary crossing via `tx.origin` | #3 | Inconclusive | `static-findings.md` confirms unsafe pattern but no direct unauthorized takeover path shown | Potentially exploitable pattern; challenge-specific exploitability unproven |

## Classification Table (Static Candidate-based)

| # | Candidate (from static-findings) | Classification | Primary Evidence | Notes |
|---|----------------------------------|----------------|------------------|-------|
| 1 | `syncDesk` raw slot write + operator invariants conflict | FP | `static-findings.md` S-01/S-04 traces + D-03 dead end | Leads to closure failure rather than solve reachability |
| 2 | `register()` one-time challenger lock | Inconclusive | `static-findings.md` S-02 trace | Depends on whether shared-instance griefing is in-scope vulnerability |
| 3 | `tx.origin` anchored auth pattern | Inconclusive | `static-findings.md` S-05 trace | Anti-pattern confirmed, exploitability in this challenge not confirmed |
| 4 | External `initialize(...)` on components | FP | `static-findings.md` candidate #4 note + `_init` immediate deployment-init path summary | No concrete bypass path to meaningful impact shown in provided notes |

## TP Details
- None confirmed under current evidence constraints.

## FP Details

### S-01 / S-03 / S-04
Blocking reason:
- The static trace indicates the final closure path is blocked by operator invariants after `syncDesk` updates state.
- As documented in `static-findings.md`, this prevents successful terminal state progression to `isSolved()`.

### Static Candidate #4 (external initializer)
Blocking reason:
- Within provided notes, no reachable exploit path is shown that turns external initializer visibility into attacker-controlled takeover impacting `isSolved()`.

## Inconclusive

### S-02 / Static Candidate #2 — First-caller lock
Blocking question: Is shared-instance DoS/griefing considered an in-scope vulnerability for this challenge environment?
Next step: Confirm deployment/verification model from challenge harness docs or runtime setup.
Priority: Medium.

### S-05 / Static Candidate #3 — `tx.origin` trust boundary
Blocking question: Can any realistic call chain bypass or abuse `tx.origin == learner` while still passing remaining stage checks?
Next step: Build focused dynamic tests for phishing-style relay and cross-contract caller substitution.
Priority: High.

## Exploit Strategy Decision
- No TP is currently confirmed from the provided evidence-only scope.
- Decision: Do not proceed to exploit development as TP-confirmed; run dynamic validation first for Inconclusive items.
