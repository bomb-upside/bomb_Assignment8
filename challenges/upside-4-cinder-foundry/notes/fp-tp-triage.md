# FP / TP Triage: upside-4-cinder-foundry

## Scope
- Evidence base is restricted to:
  - `notes/threat-model-scenarios.md`
  - `notes/static-findings.md`
- No dynamic test results are available in this phase.

## Candidate Classification Table

| # | Candidate (from static findings) | Linked Scenario | Classification | Primary Evidence | Notes |
|---|----------------------------------|-----------------|----------------|------------------|-------|
| C-01 | `tx.origin` identity in `BaseChallenge` lifecycle (`registerLearner/initializeLearner/solve`) | S-02 | FP | `BaseChallenge.sol:21-23`, `27-28`, `41-42`; route gate in `CinderRoute.sol:16-28` | Same-origin contract orchestration is required design, not cross-origin privilege bypass in current threat model |
| C-02 | First-caller operator latching in `_bindOperator()` | S-02 | FP | `CinderRoute.sol:23-28` | Operator lock only affects contracts sharing learner origin; does not bypass learner-origin requirement |
| C-03 | Public one-time `bindPeers()` in module contracts | S-03 | FP | `CinderEnvelope.sol:41-45`, `CinderProgram.sol:43-47`, `CinderReservation.sol:46-50`; factory wiring `CinderFactory.sol:25-33` | Static dead end: factory binds peers in same deployment transaction; practical pre-bind hijack path not shown |
| C-04 | Attacker-supplied code trusted by `_probe()` (`staticcall`) | S-05 | Inconclusive | Deploy + probe surfaces: `CinderEnvelope.sol:76-87`, `188-191`; `CinderProgram.sol:78-93`, `175-205`, `227-230`; `CinderReservation.sol:111-124`, `212-215` | Reachable trust boundary exists, but static-only evidence does not prove a concrete solver path that satisfies all anchor constraints |
| C-05 | Public `solve()` path based on route-state convergence | S-01, S-03 | FP | `BaseChallenge.sol:40-50`; `CinderFoundry.sol:43-48`; `CinderBundle.sol:23-54` | This is expected challenge flow, not a bypass by itself |
| C-06 | First-caller-wins challenger slot in `register()` | S-01 | FP | `Challenge.sol:10-11`, `17-18` | Griefing-style race exists conceptually, but does not provide a direct exploit path to satisfy attack objective beyond intended registration model |

## Scenario Classification Table

| # | Scenario | Classification | Evidence | Notes |
|---|----------|----------------|----------|-------|
| 1 | S-01: Public solve flow via state convergence | FP | `BaseChallenge.sol:40-50`, `CinderFoundry.sol:43-48`, `CinderBundle.sol:23-54` | Describes intended progression; no static evidence of unauthorized bypass |
| 2 | S-02: Origin/sender privilege split | FP | `BaseChallenge.sol:21-23`, `41-42`; `CinderRoute.sol:16-28` | Split is explicit design; cross-origin attacker takeover is blocked |
| 3 | S-03: Forced control through bundle trust | FP | `CinderFoundry.sol:43-48`, `CinderBundle.sol:161-200` | Trust edge is real but not itself a bypass; unsatisfied anchors return zero |
| 4 | S-04: Deterministic status progression via computed tickets | Inconclusive | Hash guards and state checks in `CinderEnvelope.sol:56-180`, `CinderProgram.sol:58-173`, `CinderReservation.sol:61-199` | Static evidence shows deterministic choreography, but no static-only proof that full chain is practical end-to-end |
| 5 | S-05: Trust-boundary crossing via deployed code probes | Inconclusive | Deploy/probe points above + runtime whitelist `CinderProgram.sol:175-205` | Candidate may be exploitable, but static-only proof is not airtight without construction validation |

## TP Details
- None in this phase.
- Reason: with no dynamic results, no candidate currently meets the "airtight logical proof of triggerability + concrete path to solved state" threshold.

## FP Details

### C-01 / C-02 — `tx.origin` + operator latching
Blocking reason: attacker still must satisfy `tx.origin == learner` and contract-caller constraints; no static evidence of cross-origin privilege takeover.
Evidence: `BaseChallenge.sol:21-23`, `41-42`; `CinderRoute.sol:16-28`.

### C-03 — Public `bindPeers()`
Blocking reason: one-time setters plus immediate factory binding in the same deployment transaction make pre-binding hijack unreachable in shown flow.
Evidence: `CinderFactory.sol:25-33`; `CinderEnvelope.sol:42`; `CinderProgram.sol:44`; `CinderReservation.sol:47`.

### C-05 — Public solve pathway
Blocking reason: `solve()` still requires all bundle anchors to pass; public visibility alone does not bypass state predicates.
Evidence: `BaseChallenge.sol:42-47`; `CinderBundle.sol:25-42`, `76-200`.

### C-06 — One-shot challenger registration
Blocking reason: impacts participation ordering, but static notes do not show a direct unauthorized state transition that bypasses verification logic for exploit completion.
Evidence: `Challenge.sol:10-11`, `17-18`; `CinderFoundry.sol:43-48`.

## Inconclusive

### C-04 / S-05 — Probe trust on attacker-supplied code
Blocking question: Can attacker-crafted runtime/artifact bytecode satisfy all cross-module probe expectations and coupling anchors under Program opcode whitelist and size constraints?
Next step: Build deterministic constructor/runtime candidates and verify each probe expectation step-by-step in local tests.
Priority: High.

### S-04 — Deterministic ticket/memo/receipt derivation
Blocking question: Is there an operationally valid sequence that computes every hash input in-order without hidden dependency deadlocks?
Next step: Script full call sequence simulation from fresh learner state and check which guard first fails.
Priority: High.

## Exploit Strategy Decision (Current Phase)
- Selected path: **None yet**.
- Decision basis: No TP confirmed with static-only airtight proof.
- Immediate focus for next phase: prioritize Inconclusive items (`S-05`, `S-04`) for runtime validation.
