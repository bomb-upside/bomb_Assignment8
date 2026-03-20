# Initial Observations: upside-4-ventus

## File Structure
- `source/Challenge.sol`: 챌린지 진입점, 단일 등록(`register`) 및 최종 판정(`isSolved()`) 제공.
- `source/BaseChallenge.sol`: 공통 라이프사이클(`registerLearner` -> `initializeLearner` -> `solve`)과 learner별 상태 맵 관리.
- `source/VentusProgramArena.sol`: 핵심 로직. 프로그램 드래프트/커밋, 실행 윈도우, 체크포인트, 최종 검증(`_verifyA`~`_verifyI`) 담당.
- `source/VentusRouter.sol`: VM 프로그램 기반 스왑 엔진.
- `source/VentusVault.sol`: maker/app/strategy/token 단위 가상 슬롯 기반 출금/입금 라우팅.
- `source/VentusToken.sol`: 커스텀 ERC20 유사 토큰(`vIN`, `vOUT`).
- `source/VentusMaker.sol`: 컨트롤러(=Arena)만 임의 호출 가능한 maker actor 프록시.

## Success Condition
- 외부 판정 함수는 `Challenge.isSolved()`이며, 내부적으로 `challenger`가 설정되어 있어야 하고 `solvedByLearner[challenger]`가 `true`여야 한다 (`Challenge.sol:30-33`).
- `challenger`는 최초 `register()` 호출 시 `tx.origin`으로 고정되며 이후 재등록 불가 (`Challenge.sol:12-21`).
- `solvedByLearner`는 `BaseChallenge.solve()`에서 `_verify(...)`가 `true`일 때만 `true`로 설정된다 (`BaseChallenge.sol:40-47`).
- `VentusProgramArena._verify()`는 A~I 9개 조건을 모두 만족해야 한다 (`VentusProgramArena.sol:802-815`).
  - 핵심 요구치: learner의 `tokenOut` 순증가 >= 300 ether (`VentusProgramArena.sol:53, 818-822`).
  - execution window 최종화/seal/증인 일치 등 상태 무결성 요구 (`VentusProgramArena.sol:854-890`).

## Contract Roles and Trust Boundaries
- Learner identity는 전반적으로 `tx.origin`에 의해 결정된다 (`Challenge.sol:21`, `BaseChallenge.sol:22,27,41`, `VentusProgramArena.sol:892-900`).
- Arena가 시스템 owner 역할:
  - `vIN`, `vOUT` owner는 Arena (`VentusProgramArena.sol:199-201`, `VentusToken.sol:21,29-34`).
  - makerActor controller는 Arena (`VentusProgramArena.sol:204`, `VentusMaker.sol:8-16`).
- Router는 주문 생성/수정/스왑을 처리하고, virtual balance 사용 시 Vault를 신뢰한다 (`VentusRouter.sol:107-118`, `230-247`).
- Vault는 `msg.sender`를 app 경계로 사용해 슬롯을 분리한다 (`VentusVault.sol:59`, `88-92`).

## Primary Solve Flow (High-level)
1. `register()`로 challenger/learner 등록 및 초기화 (`Challenge.sol:19-25`, `BaseChallenge.sol:21-38`).
2. `_init`에서 learner에게 `vIN` 12 ether 지급 (`VentusProgramArena.sol:52, 794-799`).
3. program draft 단계 함수들을 순차 호출해 프로그램 생성/검증 후 router 주문 프로그램 교체 (`VentusProgramArena.sol:288-492`).
4. witness 기반으로 execution window arm/open 후, `stageExecutionSlice` + `executeExecutionSlice` + `checkpointExecution`를 최소 3회 수행 (`VentusProgramArena.sol:515-722`, `57`).
5. `preFinalizeExecutionWindow` -> `finalizeExecutionWindow` -> `sealExecutionWindow` 후 `solve()` 호출 (`VentusProgramArena.sol:724-792`, `BaseChallenge.sol:40-50`).

## Initial Hypotheses (Unverified)
- H-01 `tx.origin` 의존 신원모델 혼선 가능성
  - Observation: 대부분의 권한/학습자 식별이 `tx.origin` 기반.
  - Evidence: `Challenge.sol:21`, `BaseChallenge.sol:22,27,41`, `VentusProgramArena.sol:892-900`.
  - Risk guess: 중간 계약 경유 호출(confused deputy/phishing path) 시 의도치 않은 learner 상태 변경 가능성.
  - Next validation: 공격자 중간계약을 통해 피해자 origin 하에서 state transition 강제 가능 여부를 테스트.

- H-02 글로벌 단일 challenger 등록에 따른 상태 선점/DoS 가능성
  - Observation: `register()`는 1회만 가능하며 challenger를 영구 고정.
  - Evidence: `Challenge.sol:12-21`.
  - Risk guess: 잘못된 계정/순서로 등록 시 이후 정상 풀이 주체가 바뀌는 운영 리스크.
  - Next validation: 배포 환경에서 인스턴스가 사용자별 분리인지 확인.

- H-03 프로그램 교체 권한 경계 점검 필요
  - Observation: learner가 조건 충족 시 `commitProgramDraft()`로 maker 주문 프로그램을 교체.
  - Evidence: `VentusProgramArena.sol:464-478`, `VentusRouter.sol:164-176`.
  - Risk guess: 설계 의도 범위를 벗어난 프로그램 구성 시 maker `vOUT` 유출 가속 가능.
  - Next validation: `_validateProgram` 제약 하에서 최대 산출량 경로(점프/수수료 조합) 정적 분석.

- H-04 execution witness 체인 우회 가능성 점검 필요
  - Observation: execution slice/checkpoint/finalize는 해시 witness 일치에 의존.
  - Evidence: `VentusProgramArena.sol:631-652`, `694-704`, `724-739`, `755-763`, `786-789`.
  - Risk guess: 컨텍스트 재사용 또는 상태 경합으로 witness 우회 가능성.
  - Next validation: 상태 전이 경계(초기화, pending flag, sliceCount) 중심으로 퍼징/단위테스트.

## Open Questions
- 챌린지 인프라가 사용자별 독립 인스턴스인지, 공용 인스턴스인지?
- `solve()` 호출 시점 전후에 off-chain verifier가 추가 조건을 확인하는지?
- `ventusNoise*` 함수가 실제 검증 경로에 영향을 주는지(현재 코드상 `_verify`에는 미참조).
