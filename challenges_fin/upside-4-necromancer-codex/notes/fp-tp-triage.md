# FP / TP Triage: upside-4-necromancer

## Classification Table

| # | Scenario ID | Description | Classification | Primary Evidence (notes only) | Notes |
|---|-------------|-------------|----------------|-------------------------------|-------|
| 1 | S-01 | `syncDesk` fixed-slot write can alter operator path | Inconclusive | `threat-model-scenarios.md` S-01, `static-findings.md` Candidate #1 + S-01 trace | High-impact candidate, but no runtime proof in provided notes |
| 2 | S-02 | Bridge actor can violate operator privilege separation | Inconclusive | `threat-model-scenarios.md` S-02, `static-findings.md` Candidate #1 + S-02 trace | Depends on S-01 storage-slot assumption being true in runtime |
| 3 | S-03 | Cross-entity forced control chain to Desk closure path | FP | `threat-model-scenarios.md` S-03, `static-findings.md` S-03 conclusion | Reachable path appears intended workflow, not a demonstrated bypass |
| 4 | S-04 | `tx.origin` + contract-caller control/status conflict | FP | `threat-model-scenarios.md` S-04, `static-findings.md` S-04 + Dead End D-01 | Outsider progression blocked by route gate |
| 5 | S-05 | Lifecycle trust-boundary crossing via public entrypoints | FP | `threat-model-scenarios.md` S-05, `static-findings.md` S-05 conclusion | No victim-state takeover without victim-origin tx in notes evidence |

## TP Details

- No TP is confirmed from static notes alone.
- Reason: TP checklist requires dynamic pass or airtight proof; provided notes leave unresolved runtime questions for S-01/S-02.

## FP Details

### S-03 — Forced cross-entity control path
- Blocking reason: no missing authorization or check bypass is demonstrated; scenario follows required stage machine as designed.
- Evidence: `static-findings.md` S-03 trace/conclusion and Candidate #3 note.

### S-04 — Control/Status conflict via tx.origin
- Blocking reason: attacker outside learner context cannot satisfy `tx.origin == learner`; direct outsider exploitation blocked.
- Evidence: `static-findings.md` S-04 trace and Dead End D-01.

### S-05 — Trust boundary crossing on lifecycle entrypoints
- Blocking reason: lifecycle functions bind state transitions to current transaction origin; third party cannot mutate victim learner state without victim-origin transaction.
- Evidence: `static-findings.md` S-05 trace/conclusion.

## Inconclusive

### S-01 — Fixed-slot write to privileged state
- Blocking question: does `sstore(6, caller())` deterministically overwrite `_activeOperator` in the actual compiled storage layout?
- Next step: produce/inspect storage layout for `NecromancerDesk` and confirm slot mapping at compile artifact level.
- Priority: High

### S-02 — Privilege separation violation
- Blocking question: after `syncDesk`, can the same helper contract satisfy `onlyActiveOperator` and all closure constraints in one consistent path?
- Next step: once S-01 slot mapping is confirmed, perform deterministic receipt-chain reconstruction and call-order validation.
- Priority: High

## Exploit Strategy Decision

- Current decision: no TP selected from provided notes-only evidence.
- Rationale: S-01/S-02 are strongest candidates but remain unproven without runtime confirmation.
- Proceed-to-next: validate S-01 storage-slot effect first, then re-evaluate S-01/S-02 classification.
