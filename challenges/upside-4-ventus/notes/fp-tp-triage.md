# FP / TP Triage: upside-4-ventus

## Scope
- Evidence sources used in this triage:
  - `notes/threat-model-scenarios.md`
  - `notes/static-findings.md`
- Dynamic test evidence was intentionally not used (per request).

## Classification Table

| # | Scenario | Classification | Primary Evidence | Notes |
|---|----------|----------------|------------------|-------|
| 1 | S-01: Learner rewrites program and reaches maker `vOUT` | TP | `static-findings.md` S-01 path + `Reachability to isSolved()` section | Static path from entrypoint to solved condition is fully connected and not blocked in notes |
| 2 | S-02: `tx.origin` privilege-separation violation via intermediary contract | Inconclusive | `static-findings.md` S-02 conclusion | Learner state-grief path is shown, but direct `isSolved()` impact as attacker exploit is not proven |
| 3 | S-03: Forced control Router -> Vault via `swap()` | FP | `static-findings.md` S-03 + Dead Ends D-03 | This is open order behavior with required payment; unauthorized free-drain claim is blocked by tx revert on input transfer failure |
| 4 | S-04: One-time global register capture/DoS | Inconclusive | `static-findings.md` S-04 conclusion | Impact depends on deployment model (shared instance vs per-user instance) |
| 5 | S-05: Trust boundary crossing via external note/witness inputs | Inconclusive | `static-findings.md` S-05 conclusion | Forged witness is blocked, but delegated-origin abuse impact severity not fully proven |

## TP Details

### S-01 — Learner program rewrite path
- Entry point: `VentusProgramArena.commitProgramDraft()` (`VentusProgramArena.sol:464-492`)
- Path summary:
  1. `register()` -> learner init
  2. draft stage progression -> `commitProgramDraft()` updates router program
  3. execution slices -> `router.swap()` -> maker `vOUT` outflow
  4. finalize/seal -> `solve()` -> `Challenge.isSolved()`
- Concrete impact:
  - learner receives `vOUT` and can satisfy `_verifyA..I` path described in static findings.
- isSolved linkage:
  - explicitly documented as reachable in `static-findings.md` (`Reachability to isSolved()` section).
- Classification rationale:
  - Based on provided notes only, this is the only candidate with an end-to-end solved path explicitly closed.

## FP Details

### S-03 — Forced control Router -> Vault via `swap()`
- Blocking reason:
  - `swap()` output transfer is not a free extraction; input transfer failure reverts entire tx, rolling back output leg.
- Evidence:
  - `static-findings.md` Dead End D-03 (`VentusRouter.sol:217-218`, `260-268`).
- Additional context:
  - Order is designed to be taker-callable, so "unauthorized forced control" 자체가 취약점 정의와 어긋남.

## Inconclusive

### S-02 — `tx.origin` privilege separation
- Blocking question:
  - Intermediary-call abuse가 learner grief를 넘어 attacker-controlled solved state로 연결되는가?
- Next step:
  - intermediary contract 기반으로 learner 상태 강제 변경 후 `isSolved()` 영향 여부를 테스트 케이스로 검증.
- Priority: Medium

### S-04 — register capture/DoS
- Blocking question:
  - 실제 운영 환경이 shared instance인가, player-isolated instance인가?
- Next step:
  - challenge deployment model 확인(인스턴스 분리 여부).
- Priority: Medium

### S-05 — external witness/note trust boundary
- Blocking question:
  - expected witness를 계산 가능한 상황에서 delegated-origin 호출이 실질 exploit 이득을 만드는가?
- Next step:
  - delegated caller 모델에서 witness lifecycle을 재현해 attacker gain 여부 검증.
- Priority: Low

## Additional Candidate From Static Findings

### C-06 — `ventusNoise*` externally mutable noise state
- Classification: FP (Informational)
- Reason:
  - `_verify` 경로와 직접 연결되지 않아 solved condition에 기여하지 않음.
- Evidence:
  - `static-findings.md` Candidate #5 (`VentusProgramArena.sol:1364-1377`, `802-815`).

## Exploit Strategy Decision (Based on Current Notes Only)

- Selected path: S-01 single-path exploitation
- Justification:
  - Provided notes 중 solved condition까지 명시적으로 이어지는 유일 경로가 S-01.
  - Other scenarios are either environment-dependent or impact proof incomplete.
- Caveat:
  - Dynamic validation이 아직 없으므로, 실제 Phase 4 착수 전 `forge test`로 재확인 필요.
