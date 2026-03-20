# FP / TP Triage: upside-4-afterimage-transit

## Scope Constraint

- 본 문서는 `threat-model-scenarios.md` + `static-findings.md`만 근거로 작성함.
- 동적 테스트(`dynamic-test-runs.md`) 근거는 사용하지 않음.

## Classification Table

| # | Scenario | Classification | Primary Evidence | Notes |
|---|----------|----------------|------------------|-------|
| 1 | S-01: first-caller challenger lock | TP | `source/Challenge.sol:10-12`, `source/Challenge.sol:17-19` | static만으로 triggerability/impact 논리 완결 가능 |
| 2 | S-02: tx.origin privilege separation confusion | Inconclusive | `source/BaseChallenge.sol:22`, `source/BaseChallenge.sol:27`, `source/BaseChallenge.sol:41` | 취약 패턴은 존재하나 `isSolved()`까지의 악용 방향 미확정 |
| 3 | S-03: unauthorized wake/shade linking | FP | `source/AfterimageFactory.sol:22-32` | same-tx 배포/링크로 선점 race 경로가 실질 차단됨 |
| 4 | S-04: control/status conflict bypass on routeAnchor | FP | `source/AfterimageBundle.sol:21-129`, `source/AfterimageTransit.sol:41-46` | bypass 가설을 막는 다중 교차검증이 명시됨 |
| 5 | S-05: trust-boundary crossing via usher contract | FP | `source/AfterimageRoute.sol:24-26`, `source/AfterimageBundle.sol:47-56` | 컨트랙트 중개 호출은 설계 요구사항이며 단독 취약점 아님 |

## TP Details

### S-01 — First-caller challenger lock (TP)

- Entry point: `Challenge.register()`
- Static path:
1. `register()`는 `challenger == address(0)`일 때 1회만 통과 (`source/Challenge.sol:10`)
2. 통과 시 `challenger = tx.origin`으로 고정 (`source/Challenge.sol:11`)
3. 이후 `isSolved()`는 고정된 `challenger`의 solve 상태만 조회 (`source/Challenge.sol:17-19`)

- Concrete impact:
  - first caller가 challenge ownership-equivalent position(`challenger`)을 선점.
  - 이후 다른 참여자는 동일 인스턴스에서 `challenger`가 될 수 없음.

- Reach to `isSolved()`:
  - `isSolved()`의 좌변 조건 `challenger != address(0)`와 조회 대상 learner identity를 공격자 기준으로 고정시키므로, solved 경로의 주체를 결정적으로 장악함.

- Why TP with static evidence only:
  - require/assignment/read 경로가 단순하고, 우회 가능성 없이 소스만으로 동작이 완전히 증명됨.

## FP Details

### S-03 — Unauthorized wake/shade linking (FP)

- Blocking reason:
  - 공격자가 `linkShade`/`linkWake`를 선점하려면 해당 신규 모듈 주소를 안 뒤, factory 내부 연속 호출보다 먼저 실행해야 함.
  - 실제로 `deploy()` 내에서 `new -> initialize -> linkShade -> linkWake -> bindLab`가 같은 트랜잭션에서 즉시 실행되어 외부 선점 타이밍이 없음.

- Evidence:
  - `source/AfterimageFactory.sol:22-32`
  - `source/AfterimageReturndata.sol:65-68`, `source/AfterimageTransient.sol:41-44`

### S-04 — routeAnchor bypass by partial desync (FP)

- Blocking reason:
  - `_verify`는 `routeAnchor != 0`을 강제하고 (`source/AfterimageTransit.sol:41-46`),
  - `routeAnchor`는 entry/participant/returndata/transient/coupling 5축을 모두 동시에 만족해야 통과.
  - 시나리오의 핵심 가정(부분 상태만으로 bypass)은 코드상 다중 교차검증에 의해 차단됨.

- Evidence:
  - `source/AfterimageBundle.sol:21-129`
  - `source/AfterimageTransit.sol:41-46`

### S-05 — Trust boundary crossing via usher contract (FP)

- Blocking reason:
  - `learnerRouteOnly`는 컨트랙트 caller를 의도적으로 요구하는 설계 (`source/AfterimageRoute.sol:24-26`).
  - 또한 bundle 검증에서 wake/shade의 learner/usher 일치가 강제되어(`source/AfterimageBundle.sol:47-56`), 단순 "attacker-controlled contract 사용" 자체는 취약점이 아니라 요구 동작임.

- Evidence:
  - `source/AfterimageRoute.sol:24-26`
  - `source/AfterimageBundle.sol:47-56`

## Inconclusive

### S-02 — tx.origin privilege separation confusion (Inconclusive)

- Blocking question:
  - `tx.origin` 기반 identity 혼동이 실제로 `isSolved()`를 공격자에게 유리하게 바꾸는 exploit path로 이어지는가?

- Why not TP yet:
  - 취약 패턴 존재는 확인되지만, 본 챌린지에서는 모듈 호출 역시 `tx.origin == learner`를 전제(`source/AfterimageRoute.sol:24`)하므로, 단순 패턴 존재만으로 solve 영향이 확정되지 않음.

- Next step:
  - attacker-controlled usher를 이용해 "victim origin 기반 상태 전이"가 공격자 solve에 연결되는지 호출 시퀀스 단위로 검증.

- Priority: Medium

## Exploit Strategy Decision (Static-only)

- 현재 static-only 기준에서 `isSolved()`에 직접 연결되는 고신뢰 TP exploit 체인은 확정되지 않음.
- 확정 TP는 S-01(ownership-style lock) 1건이며, 이는 인스턴스 주체 선점/DoS 성격.
- 실제 플래그 획득 경로 결정을 위해서는 S-02 재검증(또는 신규 시나리오 발굴)과 동적 검증이 필요.
