# Threat Model & Scenarios: upside-4-afterimage-transit

## 6-Axis Classification

### Actor
- Actor: Learner EOA (`tx.origin`)
  - Privilege: `registerLearner`, `initializeLearner`, `solve` 대상 식별자.
  - Evidence: `tx.origin` 사용 (`source/BaseChallenge.sol:22,27,41`).
- Actor: Challenger EOA (최초 `register()` 호출자)
  - Privilege: 최종 `isSolved()` 판정의 기준 주체.
  - Evidence: `challenger = tx.origin` (`source/Challenge.sol:9-12`).
- Actor: Attacker-controlled Orchestrator Contract
  - Privilege: `learnerRouteOnly`를 만족하는 실제 호출자(`msg.sender`)로 모듈 상태 머신 진행.
  - Evidence: `msg.sender != tx.origin && msg.sender.code.length > 0` 강제 (`source/AfterimageRoute.sol:24-26`).
- Actor: Factory contract
  - Privilege: 모듈 생성, 상호 링크, oracle `bindLab` 수행.
  - Evidence: `deploy()` 내부 호출 체인 (`source/AfterimageFactory.sol:22-35`).

### Entity
- Entity: `Challenge`
  - Role: 등록 및 문제 성공 조건 노출.
  - Boundary: `register()` 1회 제한 외 별도 권한 제어 없음.
  - Evidence: `require(challenger == address(0))` (`source/Challenge.sol:9-15`).
- Entity: `BaseChallenge`
  - Role: 등록/초기화/검증 플로우 관리.
  - Boundary: learner 식별에 `tx.origin` 사용.
  - Evidence: `registerLearner/initializeLearner/solve` (`source/BaseChallenge.sol:21-51`).
- Entity: `AfterimageTransit`
  - Role: learner별 구성요소 주소 보관 + `_verify`로 정답 판정.
  - Evidence: 매핑 및 `_verify` (`source/AfterimageTransit.sol:14-51`).
- Entity: `AfterimageReturndata`
  - Role: oversize 관찰 및 bounded copy 결과 봉인.
  - Boundary: `learnerRouteOnly` + 단일 `usher`.
  - Evidence: 엔트리 함수와 `_bindOperator` (`source/AfterimageReturndata.sol:70-238`).
- Entity: `AfterimageTransient`
  - Role: transient storage 관찰 결과(`successMask`) 축적.
  - Boundary: `learnerRouteOnly` + 단일 `usher`.
  - Evidence: 엔트리 함수와 `_bindOperator` (`source/AfterimageTransient.sol:46-183`).
- Entity: `AfterimageBundle`
  - Role: 두 모듈 상태를 종합해 route anchor 생성.
  - Evidence: `routeAnchor`와 하위 anchor 검증 (`source/AfterimageBundle.sol:21-129`).
- Entity: `AfterimageHarness`
  - Role: transient lock open/abort/settle 동작 제공.
  - Boundary: 관찰 함수 `draftOpen()`은 observer 제한.
  - Evidence: `require(msg.sender == _observer)` (`source/AfterimageHarness.sol:38-45`).
- Entity: `AfterimageOracleBounded/Oversize`
  - Role: blob/fingerprint 산출.
  - Boundary: `boundLab[msg.sender]` 기반 제한.
  - Evidence: `blobWords/fingerprint` (`source/AfterimageOracle.sol:20-23,52-60`).

### Asset
- Asset: `solvedByLearner[challenger]` (최종 성공 비트)
  - Impact: `Challenge.isSolved()` true 여부 직접 결정.
  - Evidence: `source/Challenge.sol:17-19`, `source/BaseChallenge.sol:45-47`.
- Asset: learner별 컴포넌트 매핑(`bundleByLearner`, `returndataByLearner`, `transientByLearner`)
  - Impact: `_verify` 진입 및 유효성 판정 기반.
  - Evidence: `source/AfterimageTransit.sol:14-16,41-50`.
- Asset: `AfterimageReturndata` 핵심 상태(`sawCapRevert`, `surveyCommit`, `spoolGlyph`, `lacquerMark`, copy hash/size)
  - Impact: `AfterimageBundle._returndataAnchor()` 통과 요건.
  - Evidence: `source/AfterimageBundle.sol:58-81`.
- Asset: `AfterimageTransient` 핵심 상태(`successMask==0x0F`, `nightMark`, 단계 플래그)
  - Impact: `AfterimageBundle._transientAnchor()` 통과 요건.
  - Evidence: `source/AfterimageBundle.sol:83-105`.
- Asset: `usher` 고정성과 라우트 해시 체인(`ribbonRoute`, `ribbonKnot`)
  - Impact: 모듈 간 티켓/영수증 일관성.
  - Evidence: `_bindOperator`와 각 expected hash 계산 (`source/AfterimageReturndata.sol:74-83,231-238`, `source/AfterimageTransient.sol:50-59,176-183`).

### Flow
- Flow: 등록/초기화
  - `Challenge.register()` -> `this.registerLearner()` -> `this.initializeLearner()` -> `AfterimageTransit._init()` -> `AfterimageFactory.deploy()`.
  - Asset affected: learner별 컴포넌트 매핑 및 seed 초기화.
  - Evidence: `source/Challenge.sol:9-15`, `source/BaseChallenge.sol:21-38`, `source/AfterimageTransit.sol:34-39`, `source/AfterimageFactory.sol:18-36`.
- Flow: Returndata 경로
  - `liftVeil -> tasteWake -> windSpool -> sipSpool -> lacquerSpool`.
  - External calls: oversize/bounded oracle 호출, `address(this).call(relayBounce)`.
  - Asset affected: `lacquerMark`, copied hash/size.
  - Evidence: `source/AfterimageReturndata.sol:70-192,194-229`.
- Flow: Transient 경로
  - `tieRibbon -> pressGlass -> echoGlass -> pinLantern -> snuffLantern -> nameNight`.
  - External calls: harness 함수 호출/관찰.
  - Asset affected: `successMask`, `nightMark`, `ribbonKnot`.
  - Evidence: `source/AfterimageTransient.sol:46-174`.
- Flow: 최종 검증
  - `solve()` -> `_verify()` -> `bundle.routeAnchor(learner)` -> sub-anchor 집계.
  - Asset affected: `solvedByLearner[learner]`.
  - Evidence: `source/BaseChallenge.sol:40-50`, `source/AfterimageTransit.sol:41-46`, `source/AfterimageBundle.sol:21-39`.

### Status
- Status: challenger는 단 1회 설정 가능.
  - Evidence: `require(challenger == address(0))` (`source/Challenge.sol:9-11`).
- Status: learner는 `registered` 이후에만 `initialize`, `initialize` 이후에만 `solve` 가능.
  - Evidence: `source/BaseChallenge.sol:28-34,42-44`.
- Status: route 초기화 후에만 module 함수 호출 가능.
  - Evidence: `_initializeRoute` + `_learnerRouteOnly` (`source/AfterimageRoute.sol:16-26`).
- Status: `usher`는 첫 호출자 컨트랙트로 고정.
  - Evidence: `_bindOperator` (`source/AfterimageReturndata.sol:231-238`, `source/AfterimageTransient.sol:176-183`).
- Status: Transient 성공 비트는 단계적으로 `0x01 -> 0x03 -> 0x07 -> 0x0F` 축적.
  - Evidence: `successMask |= ...` (`source/AfterimageTransient.sol:76,102,130,151`).

### Control
- Control: `learnerRouteOnly` (권한 경계 핵심)
  - Rule: `tx.origin == learner` and `msg.sender` must be contract.
  - Evidence: `source/AfterimageRoute.sol:22-26`.
- Control: 단일 오퍼레이터 제약
  - Rule: 첫 호출자가 `usher`; 이후 모두 동일한 `msg.sender` 강제.
  - Evidence: `_bindOperator` 두 모듈 공통 구현.
- Control: 단계별 해시 검증
  - Rule: 각 단계의 memo/ticket/receipt를 `keccak256` 기대값과 비교.
  - Evidence: `BadTicket/InvalidPayload` 발생 로직 (`source/AfterimageReturndata.sol:74-165`, `source/AfterimageTransient.sol:50-165`).
- Control: 오라클 접근 제어
  - Rule: `boundLab[msg.sender]`여야 데이터 조회 가능.
  - Evidence: `source/AfterimageOracle.sol:20-23,52-59`.
- Control: 팩토리/링크 관련 제약 미약
  - Rule: `deploy`, `initialize`, `linkShade`, `linkWake`에 caller 제한 없음(단, 일회성 바인딩은 존재).
  - Evidence: `source/AfterimageFactory.sol:18-36`, `source/AfterimageReturndata.sol:46-68`, `source/AfterimageTransient.sol:41-44`.

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | Challenge | external | challenger 1회 설정 후 learner 등록/초기화 (`source/Challenge.sol:9-15`) |
| `isSolved()` | Challenge | external view | challenger 기준 solved 반환 (`source/Challenge.sol:17-19`) |
| `registerLearner()` | BaseChallenge | external | `tx.origin` 등록 (`source/BaseChallenge.sol:21-24`) |
| `initializeLearner()` | BaseChallenge | external | seed 생성 및 `_init` 호출 (`source/BaseChallenge.sol:26-38`) |
| `solve()` | BaseChallenge | external | `_verify` 통과 시 solved set (`source/BaseChallenge.sol:40-50`) |
| `isSolved(address)` | BaseChallenge | external view | learner solved 조회 (`source/BaseChallenge.sol:53-55`) |
| `isRegistered(address)` | BaseChallenge | external view | 등록 여부 조회 (`source/BaseChallenge.sol:57-59`) |
| `isInitialized(address)` | BaseChallenge | external view | 초기화 여부 조회 (`source/BaseChallenge.sol:61-63`) |
| `targetAddress()` | AfterimageTransit | external view | self 주소 반환 (`source/AfterimageTransit.sol:30-32`) |
| `deploy(address,bytes32)` | AfterimageFactory | external | 모듈 배포 및 링크/바인딩 (`source/AfterimageFactory.sol:18-36`) |
| `initialize(address,bytes32,address,address)` | AfterimageReturndata | external | route 초기화/seed/oracle 설정 (`source/AfterimageReturndata.sol:46-63`) |
| `linkShade(address)` | AfterimageReturndata | external | shadeModule 1회 설정 (`source/AfterimageReturndata.sol:65-68`) |
| `liftVeil(bytes32,bytes32)` | AfterimageReturndata | external | returndata 단계 1 (`source/AfterimageReturndata.sol:70-83`) |
| `tasteWake(uint256,bytes32)` | AfterimageReturndata | external | oversize 경로 관찰 (`source/AfterimageReturndata.sol:85-107`) |
| `windSpool(uint256,bytes32,bytes32)` | AfterimageReturndata | external | bounded copy 준비 (`source/AfterimageReturndata.sol:109-134`) |
| `sipSpool(bytes32)` | AfterimageReturndata | external | bounded copy 실행 (`source/AfterimageReturndata.sol:136-150`) |
| `lacquerSpool(bytes32)` | AfterimageReturndata | external | copy 결과 봉인 (`source/AfterimageReturndata.sol:152-192`) |
| `relayBounce(uint8,uint256)` | AfterimageReturndata | external | self-call 전용 bounce (`source/AfterimageReturndata.sol:194-212`) |
| `linkWake(address)` | AfterimageTransient | external | wakeModule 1회 설정 (`source/AfterimageTransient.sol:41-44`) |
| `tieRibbon(bytes32,bytes32)` | AfterimageTransient | external | transient 단계 1 (`source/AfterimageTransient.sol:46-59`) |
| `pressGlass(bytes32)` | AfterimageTransient | external | sticky observation (`source/AfterimageTransient.sol:61-80`) |
| `echoGlass(bytes32,bytes32)` | AfterimageTransient | external | rollback observation (`source/AfterimageTransient.sol:82-106`) |
| `pinLantern(bytes32,bytes32)` | AfterimageTransient | external | cleanup arm (`source/AfterimageTransient.sol:108-134`) |
| `snuffLantern(bytes32)` | AfterimageTransient | external | cleanup execute (`source/AfterimageTransient.sol:136-154`) |
| `nameNight(bytes32)` | AfterimageTransient | external | lifecycle seal (`source/AfterimageTransient.sol:156-174`) |
| `openDraft()` | AfterimageHarness | external | transient lock = 1 (`source/AfterimageHarness.sol:12-16`) |
| `openThenAbort()` | AfterimageHarness | external | lock 후 revert (`source/AfterimageHarness.sol:18-23`) |
| `openThenSettle()` | AfterimageHarness | external | lock set/unset (`source/AfterimageHarness.sol:25-30`) |
| `clearDraft()` | AfterimageHarness | external | transient lock = 0 (`source/AfterimageHarness.sol:32-36`) |
| `draftOpen()` | AfterimageHarness | external view | observer만 조회 가능 (`source/AfterimageHarness.sol:38-45`) |
| `bindLab(address)` | AfterimageOracleBounded | external | controller만 lab 바인딩 (`source/AfterimageOracle.sol:15-18`) |
| `blobWords(uint256,bytes32)` | AfterimageOracleBounded | external view | boundLab만 blob 조회 (`source/AfterimageOracle.sol:20-23`) |
| `bindLab(address)` | AfterimageOracleOversize | external | controller만 lab 바인딩 (`source/AfterimageOracle.sol:47-50`) |
| `blobWords(uint256,bytes32)` | AfterimageOracleOversize | external view | boundLab만 blob 조회 (`source/AfterimageOracle.sol:52-55`) |
| `fingerprint(uint256,bytes32)` | AfterimageOracleOversize | external view | boundLab만 fingerprint 조회 (`source/AfterimageOracle.sol:57-60`) |
| `components()` | AfterimageBundle | external view | wake/shade 주소 조회 (`source/AfterimageBundle.sol:17-19`) |
| `routeAnchor(address)` | AfterimageBundle | external view | 종합 검증 anchor 생성 (`source/AfterimageBundle.sol:21-39`) |

## Scenario Candidates

### S-01 (Pattern 01: Actor -> Entity -> Asset)
Due to `learnerRouteOnly` requiring contract-origin split and deterministic hash gates, an attacker-controlled contract can act on `AfterimageReturndata/AfterimageTransient` via `liftVeil()/tieRibbon()` chain and impact `solvedByLearner[challenger]`.
- EntryPoint: `AfterimageReturndata.liftVeil`, `AfterimageTransient.tieRibbon`
- Evidence: `source/AfterimageRoute.sol:24-26`, `source/AfterimageReturndata.sol:70-83`, `source/AfterimageTransient.sol:46-59`
- Status: Unverified

### S-02 (Pattern 02: Actor Privilege Separation Violation)
Due to `Challenge.register()` binding `challenger = tx.origin` only once, an unauthorized front-runner can act on `Challenge` via `register()` and impact ownership of final solve credit asset.
- EntryPoint: `Challenge.register`
- Evidence: `source/Challenge.sol:9-15`
- Status: Unverified

### S-03 (Pattern 03: Forced Control Between Entities)
Due to unrestricted `AfterimageFactory.deploy`, an unauthorized actor can act on Factory via `deploy()` to force-create externally callable module sets and impact trust assumptions of `AfterimageOracle`/module binding assets.
- EntryPoint: `AfterimageFactory.deploy`
- Evidence: `source/AfterimageFactory.sol:18-36`
- Status: Unverified

### S-04 (Pattern 04: Control / Status Conflict)
Due to `initialize` and `link*` functions being externally callable before intended sequencing, an unauthorized actor can act on module initialization status via `initialize()/linkShade()/linkWake()` and impact route integrity assets.
- EntryPoint: `AfterimageReturndata.initialize`, `AfterimageReturndata.linkShade`, `AfterimageTransient.linkWake`
- Evidence: `source/AfterimageReturndata.sol:46-68`, `source/AfterimageTransient.sol:41-44`
- Status: Unverified

### S-05 (Pattern 05: Trust Boundary Crossing)
Due to cross-contract trust on externally supplied `msg.sender` identity and hash material, an attacker-controlled orchestrator can act on trusted route state via `*_bindOperator()`-triggering entrypoints and impact `usher/ribbonRoute` anchor assets.
- EntryPoint: first calls to `liftVeil()` and `tieRibbon()`
- Evidence: `source/AfterimageReturndata.sol:231-238`, `source/AfterimageTransient.sol:176-183`
- Status: Unverified

### S-06 (Pattern 01 extension)
Due to public `registerLearner()/initializeLearner()` and `tx.origin` binding, an attacker can act on BaseChallenge lifecycle via direct calls and impact learner registration state outside intended `register()` UX flow.
- EntryPoint: `BaseChallenge.registerLearner`, `BaseChallenge.initializeLearner`
- Evidence: `source/BaseChallenge.sol:21-38`
- Status: Unverified

### S-07 (Pattern 04 extension)
Due to explicit oversize revert observation requirement (`sawCapRevert`), an attacker can act on returndata execution via `tasteWake()` and impact downstream `surveyCommit`/`lacquerMark` status if cap logic can be desynced.
- EntryPoint: `AfterimageReturndata.tasteWake`
- Evidence: `source/AfterimageReturndata.sol:94-107,194-205`
- Status: Unverified

## Quarantine

### Q-01 — Oracle controller takeover by storage corruption
- Issue: 오라클 `controller`를 변조하면 임의 lab 바인딩으로 신뢰 경계 붕괴 가능.
- Reason for quarantine: 현재 소스에는 controller를 바꾸는 reachable entrypoint 없음 (`immutable`, constructor only).
- Revisit if: 프록시/delegatecall/외부 업그레이드 경로가 추가로 확인될 때.

### Q-02 — Bundle internal anchor short-circuit manipulation
- Issue: internal `_entryAnchor/_participantAnchor/...`를 직접 우회해 `routeAnchor`를 조작할 수 있다는 가설.
- Reason for quarantine: internal 함수 직접 호출 entrypoint가 없음. 실질적으로는 upstream 상태 조작 시나리오로 환원됨.
- Revisit if: bundle 대체/상속 배포나 low-level delegate 컨텍스트가 발견될 때.
