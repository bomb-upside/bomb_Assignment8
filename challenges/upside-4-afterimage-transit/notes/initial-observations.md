# Initial Observations: upside-4-afterimage-transit

## File Structure
- `source/Challenge.sol`
  - 사용자 진입 계약. `register()`로 challenger를 1회 설정하고 내부적으로 `registerLearner()`, `initializeLearner()`를 호출함.
- `source/BaseChallenge.sol`
  - 공통 수명주기(등록/초기화/검증/solve 상태 저장)를 담당.
- `source/AfterimageTransit.sol`
  - 본 문제 구현. learner별로 `returndata`, `transient`, `bundle` 컴포넌트를 생성/추적하고 `_verify`로 정답 판정.
- `source/AfterimageFactory.sol`
  - 모듈 배포 및 상호 링크/오라클 바인딩 수행.
- `source/AfterimageReturndata.sol`
  - returndata 관련 단계(oversize 관찰/bounded copy/마감)를 담당.
- `source/AfterimageTransient.sol`
  - transient storage 관찰 단계(열기/롤백/정리)를 담당.
- `source/AfterimageBundle.sol`
  - 두 모듈의 상태를 종합 검증해 `routeAnchor` 생성.
- `source/AfterimageRoute.sol`
  - `learnerRouteOnly` 접근 제어(핵심: `tx.origin == learner` + `msg.sender`는 컨트랙트).
- `source/AfterimageHarness.sol`
  - transient storage (`tstore/tload`) 관찰용 테스트 하니스.
- `source/AfterimageOracle.sol`
  - bounded/oversize oracle. 바인딩된 호출자만 데이터 접근 가능.

## Success Condition
- 최종 조건은 `Challenge.isSolved()`가 `true`를 반환하는 것.
- 구체식: `challenger != address(0) && solvedByLearner[challenger]` (`source/Challenge.sol:17-19`).
- `solvedByLearner[challenger]`는 `solve()` 호출 시 `_verify(learner, seed)`가 참이면 설정됨 (`source/BaseChallenge.sol:40-50`).
- 본 문제에서 `_verify`는 learner의 `bundle.routeAnchor(learner) != 0`을 요구 (`source/AfterimageTransit.sol:41-46`).

## Contract Roles (Phase 1)
- `Challenge`
  - 퍼블릭 엔트리포인트: `register()`, `isSolved()`.
  - `register()`는 최초 호출자 `tx.origin`을 challenger로 고정함 (`source/Challenge.sol:9-15`).
- `BaseChallenge`
  - `registerLearner()`: `tx.origin` 등록 (`source/BaseChallenge.sol:21-24`).
  - `initializeLearner()`: seed 생성 및 `_init` 1회 실행 (`source/BaseChallenge.sol:26-38`).
  - `solve()`: 등록/초기화 확인 후 `_verify`로 solved 반영 (`source/BaseChallenge.sol:40-51`).
- `AfterimageTransit`
  - `_init`: factory를 통해 모듈 3종 배포 및 learner 매핑에 저장 (`source/AfterimageTransit.sol:34-39`).
  - `_verify`: 컴포넌트 존재 + bundle anchor 유효성 확인 (`source/AfterimageTransit.sol:41-51`).
- `AfterimageReturndata` + `AfterimageTransient`
  - 둘 다 `learnerRouteOnly` + 단일 `usher` 바인딩으로 상태 머신 진행.
  - 올바른 순서/티켓/영수증 해시를 맞춰야 최종 마크가 채워짐.

## Initial Attack Surface Summary
- 외부 사용자 직접 진입점(고가치)
  - `register()`, `registerLearner()`, `initializeLearner()`, `solve()`.
- learner 제약 하 모듈 진입점
  - Returndata: `liftVeil`, `tasteWake`, `windSpool`, `sipSpool`, `lacquerSpool`.
  - Transient: `tieRibbon`, `pressGlass`, `echoGlass`, `pinLantern`, `snuffLantern`, `nameNight`.
- 초기화/연결 진입점
  - Returndata `initialize`, `linkShade`; Transient `linkWake`; Factory `deploy`; Oracle `bindLab`.

## Initial Hypotheses (Unverified)
- H1. `tx.origin` 기반 식별(`BaseChallenge`, `AfterimageRoute`)은 프록시 호출/중계 컨트랙트를 통해 의도치 않은 권한 결합을 만들 수 있다.
- H2. `initialize`/`linkShade`/`linkWake`가 무권한 외부함수이므로, factory 초기화 타이밍 이전 선점 가능성이 이론상 존재한다.
- H3. `usher`는 최초 호출자 컨트랙트로 고정되므로, 공격자가 제어하는 오케스트레이터 컨트랙트 하나로 두 모듈 상태를 동기화해 정상 경로를 완성할 수 있다.
- H4. 오라클 데이터 자체는 결정적(deterministic)이고 seed 기반이므로, 핵심 난점은 크립토 해시 체인 계산과 상태 전이 순서 충족이다.

## Open Questions / Uncertainties
- Q1. 실배포 환경에서 `register()` 외에 `registerLearner()`/`initializeLearner()` 직접 호출이 의도된 경로인지 여부 (UX 관점).
- Q2. `linkShade`/`linkWake` 선점 가능성이 실제로 exploitable한지(배포 트랜잭션 원자성 때문에 FP 가능성 큼).
- Q3. `challenge_info.json`/추가 검증기에서 `solve()` 호출 주체 또는 호출 순서에 추가 제약이 있는지.
