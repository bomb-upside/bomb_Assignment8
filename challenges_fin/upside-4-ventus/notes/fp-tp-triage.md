# FP / TP Triage: upside-4-ventus

## Scope and Constraint

- Sources used: `notes/threat-model-scenarios.md`, `notes/static-findings.md` only
- Dynamic results: unavailable
- TP standard applied: static proof must be airtight and show contribution to `isSolved()`

## Classification Table

| # | Scenario | Classification | Primary Evidence | Notes |
|---|----------|----------------|------------------|-------|
| 1 | S-01: first-caller challenger lock via `register()` | Inconclusive | `Challenge.sol:12-13`, `19-22`, `30-33` | Behavior is real, but whether it is exploitable vulnerability vs intended single-registrant design is not provable from static notes only. |
| 2 | S-02: `tx.origin` identity confusion in lifecycle | Inconclusive | `BaseChallenge.sol:21-22`, `26-27`, `40-41` | Anti-pattern clearly exists and is triggerable, but direct path to attacker-beneficial `isSolved` outcome is not statically proven. |
| 3 | S-03: learner forces maker/router control via draft commit | FP | `VentusProgramArena.sol:464-478`, `1325-1330`; `static-findings` S-03 verdict | This path is intentionally exposed challenge flow with stage and validation checks; not a privilege bypass in provided model. |
| 4 | S-04: deterministic witness model bypass | FP | `VentusProgramArena.sol:506-508`, `529-532`, `647-648`, `701-703`, `736-739`, `786-788`; `999-1173` | Deterministic witness derivation does not bypass checks; equality checks remain enforced at each stage. |
| 5 | S-05: untrusted VM program trust-boundary crossing | FP | `VentusProgramArena.sol:1198-1288`; `VentusRouter.sol:271-393` | Program control is constrained and appears to be core puzzle mechanism, not unintended trust break. |
| 6 | S-06: open `swap()` grief/front-run surface | Inconclusive | `VentusRouter.sol:193-215` | Permissionless taking is real; impact against solveability/flag path is not statically resolved. |
| 7 | S-07: transfer-out before transfer-in reentrancy pattern | FP | `VentusRouter.sol:217-218`, `230-269`; dead-end D-01 in static findings | In this deployment, token path uses local `VentusToken` without callback hooks; stated exploit path is blocked in static evidence. |

## TP Details

No TP is confirmed under the required standard (static-only + direct contribution to `isSolved()`).

## FP Details

### S-03 — Learner forces maker/router control

- Blocking reason: scenario frames this as unauthorized privilege takeover, but code shows this is intended learner flow gated by `_activeLearner`, draft stage progression, and `_validateProgram`.
- Evidence: `VentusProgramArena.sol:464-478`, `902-919`, `1198-1288`.

### S-04 — Witness control/status bypass

- Blocking reason: no bypass primitive identified; each stage compares provided witness with deterministic expected value and reverts on mismatch.
- Evidence: `VentusProgramArena.sol:506-508`, `529-532`, `647-648`, `701-703`, `736-739`, `786-788`.

### S-05 — Trust boundary crossing via custom VM program

- Blocking reason: custom program is expected feature and constrained by validator (required opcodes, valid jump targets, minimum fees, deadline constraints).
- Evidence: `VentusProgramArena.sol:1198-1288`, `945-990`; `VentusRouter.sol:271-393`.

### S-07 — Settlement ordering reentrancy

- Blocking reason: suspected callback/reentrancy surface is neutralized in current challenge token implementation used by arena (`VentusToken` has no external callback during transfer operations).
- Evidence: `VentusRouter.sol:217-218`, `230-269`; `VentusToken.sol:44-67`, `78-90`; static dead-end D-01.

## Inconclusive

### S-01 — First-caller challenger lock (Inconclusive)

- Open question: Is one-time global challenger binding an intended environment assumption or a race-condition vulnerability in actual deployment workflow?
- Next step: Verify platform registration semantics and whether attacker can front-run intended participant in real challenge lifecycle.
- Priority: Medium.

### S-02 — `tx.origin` identity confusion (Inconclusive)

- Open question: Can this identity confusion be weaponized to produce attacker-beneficial solve/flag capture, not only victim-state mutation?
- Next step: Build minimal PoC call chain proving beneficial state transition toward `isSolved()` under platform actor model.
- Priority: High.

### S-06 — Open swap grief/front-run (Inconclusive)

- Open question: Does third-party swap activity practically block or materially alter a valid solve path for challenger in deployment conditions?
- Next step: Simulate concurrent external fills against programmable order and measure effect on A..I verify constraints.
- Priority: Medium.

## Exploit Strategy Decision

- Current decision: Do not enter exploit development based on TP set yet.
- Reason: TP count is 0 under static-only evidence standard.
- Recommended next phase: dynamic validation for S-02 and S-06 first, then re-triage.

