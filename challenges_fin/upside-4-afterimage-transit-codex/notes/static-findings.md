# Static Findings: upside-4-afterimage-transit

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | `register()`, `registerLearner()`, `initializeLearner()`, `solve()` | `Challenge`, `BaseChallenge` | identity를 `tx.origin`으로 식별 (phishing/privilege confusion surface) | `source/Challenge.sol:11`, `source/BaseChallenge.sol:22`, `source/BaseChallenge.sol:27`, `source/BaseChallenge.sol:41` | S-02, S-05 | Unverified |
| 2 | `register()` | `Challenge` | 최초 호출자 선점으로 challenger 영구 고정 (first-caller lock) | `source/Challenge.sol:10-12` | S-01 | Unverified (likely design-intent) |
| 3 | `linkShade()`, `linkWake()` | `AfterimageReturndata`, `AfterimageTransient` | 1회 링크 함수에 caller 제한 부재 | `source/AfterimageReturndata.sol:65-68`, `source/AfterimageTransient.sol:41-44` | S-03 | Unverified (likely blocked by deployment order) |
| 4 | `initialize()` | `AfterimageReturndata` | external initializer, explicit caller restriction 없음 | `source/AfterimageReturndata.sol:46-53`, `source/AfterimageRoute.sol:16-20` | S-03 | Unverified (likely blocked by same-tx factory init) |
| 5 | `deploy(address,bytes32)` | `AfterimageFactory` | 누구나 임의 learner/seed로 모듈 세트 생성 가능 | `source/AfterimageFactory.sol:18-21` | S-04 | Unverified (impact on challenge state unclear) |

## Vulnerability Class Checklist

| Class | Result | Notes |
|-------|--------|-------|
| Access Control | Present (risk surface) | `tx.origin` identity, 일부 external setup 함수 caller restriction 약함 |
| Reentrancy | Absent (high confidence) | state-changing 함수들은 주로 strict precondition/state-machine 기반, 재진입 이득 경로 미확인 |
| Arithmetic | Absent (high confidence) | Solidity `0.8.24` overflow checks, `unchecked` 블록 없음 |
| Oracle / Price | N/A | 가격/AMM oracle 모델 아님; deterministic blob oracle |
| Signature / Permit | N/A | ECDSA/permit 미사용 |
| Flash Loan | N/A | 금융 상태값/담보 구조 없음 |
| Delegatecall / Proxy | Absent | `delegatecall`/proxy 패턴 없음 |
| ERC20 Quirks | N/A | ERC20 상호작용 없음 |
| Storage Collisions | Absent | 업그레이드형 proxy/storage-slot 패턴 없음 |
| Randomness / Ordering | Limited | `first-caller lock` ordering 민감성 존재 (`register`) |
| Trust Assumptions | Present | oracle/harness/module 간 외부 호출 결과를 상태 전이에 신뢰적으로 사용 |

## Entry Point List

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| `register()` | Challenge | external | yes (`this.registerLearner`, `this.initializeLearner`) | `challenger == address(0)` |
| `isSolved()` | Challenge | external view | no | none |
| `problemName()` | AfterimageTransit | public pure | no | none |
| `problemHash()` | AfterimageTransit | public pure | no | none |
| `targetAddress()` | AfterimageTransit | external view | no | none |
| `registerLearner()` | BaseChallenge | external | no | none (uses `tx.origin`) |
| `initializeLearner()` | BaseChallenge | external | yes (via `_init` override path) | requires registered learner |
| `solve()` | BaseChallenge | external | yes (via `_verify` override path) | requires registered + initialized learner |
| `isSolved(address)` | BaseChallenge | external view | no | none |
| `isRegistered(address)` | BaseChallenge | external view | no | none |
| `isInitialized(address)` | BaseChallenge | external view | no | none |
| `deploy(address,bytes32)` | AfterimageFactory | external | yes (new+initialize+link+bind) | none |
| `components()` | AfterimageBundle | external view | no | none |
| `routeAnchor(address)` | AfterimageBundle | external view | yes (wake/shade view calls) | none |
| `initialize(...)` | AfterimageReturndata | external | no | one-time route init only |
| `linkShade(address)` | AfterimageReturndata | external | no | one-time only |
| `liftVeil(...)` | AfterimageReturndata | external | no | `learnerRouteOnly` + operator lock |
| `tasteWake(...)` | AfterimageReturndata | external | yes (`address(this).call(...)`) | `learnerRouteOnly` + operator lock |
| `windSpool(...)` | AfterimageReturndata | external | yes (`IAfterimageTransient(...).sawVelvet`) | `learnerRouteOnly` + operator lock |
| `sipSpool(bytes32)` | AfterimageReturndata | external | yes (`boundedOracle` low-level call) | `learnerRouteOnly` + operator lock |
| `lacquerSpool(bytes32)` | AfterimageReturndata | external | yes (`IAfterimageTransient` reads) | `learnerRouteOnly` + operator lock |
| `relayBounce(uint8,uint256)` | AfterimageReturndata | external | yes (`oversizeOracle` low-level call) | `msg.sender == address(this)` |
| `linkWake(address)` | AfterimageTransient | external | no | one-time only |
| `tieRibbon(...)` | AfterimageTransient | external | no | `learnerRouteOnly` + operator lock |
| `pressGlass(bytes32)` | AfterimageTransient | external | yes (wake view + harness calls) | `learnerRouteOnly` + operator lock |
| `echoGlass(...)` | AfterimageTransient | external | yes (wake view + harness low-level call) | `learnerRouteOnly` + operator lock |
| `pinLantern(...)` | AfterimageTransient | external | yes (wake view + harness calls) | `learnerRouteOnly` + operator lock |
| `snuffLantern(bytes32)` | AfterimageTransient | external | yes (wake view + harness call) | `learnerRouteOnly` + operator lock |
| `nameNight(bytes32)` | AfterimageTransient | external | yes (`IAfterimageReturndata` reads) | `learnerRouteOnly` + operator lock |
| `bindLab(address)` | AfterimageOracleBounded | external | no | `msg.sender == controller` |
| `blobWords(uint256,bytes32)` | AfterimageOracleBounded | external view | no | `boundLab[msg.sender]` |
| `bindLab(address)` | AfterimageOracleOversize | external | no | `msg.sender == controller` |
| `blobWords(uint256,bytes32)` | AfterimageOracleOversize | external view | no | `boundLab[msg.sender]` |
| `fingerprint(uint256,bytes32)` | AfterimageOracleOversize | external view | no | `boundLab[msg.sender]` |
| `openDraft()` | AfterimageHarness | external | no | none |
| `openThenAbort()` | AfterimageHarness | external | no | none |
| `openThenSettle()` | AfterimageHarness | external | no | none |
| `clearDraft()` | AfterimageHarness | external | no | none |
| `draftOpen()` | AfterimageHarness | external view | no | `msg.sender == _observer` |

## End-to-End Path Traces

### S-01: First-caller lock on challenger

1. 임의 EOA A가 `Challenge.register()` 호출
2. `require(challenger == address(0))` 통과 후 `challenger = tx.origin`로 A 고정
3. 이후 다른 사용자의 `register()`는 동일 require에서 revert
4. `Challenge.isSolved()`는 `solvedByLearner[challenger]`만 검사하므로 solve 주체가 A에 종속됨

Asset impact:
- `solvedByLearner[challenger]`의 주체가 선점됨

Evidence:
- `source/Challenge.sol:10-12`, `source/Challenge.sol:17-19`

Static verdict:
- 동작은 명확하지만 CTF 설계 의도 가능성이 높아 TP/FP 미확정.

### S-02: `tx.origin` identity confusion path

1. lifecycle 함수들이 learner를 모두 `tx.origin`에서 읽음 (`registerLearner`, `initializeLearner`, `solve`)
2. 공격 컨트랙트/중개 컨트랙트가 호출 체인에 있어도 learner identity는 tx origin EOA로 귀속
3. 따라서 호출 주체(`msg.sender`)와 권한 주체(`tx.origin`)가 분리되는 구조가 성립

Asset impact:
- learner 기준 상태(`registeredByLearner`, `initialized`, `solvedByLearner`) 변경 주체 혼동 가능성

Evidence:
- `source/BaseChallenge.sol:22`, `source/BaseChallenge.sol:27`, `source/BaseChallenge.sol:41`

Static verdict:
- 보안 취약 패턴은 존재하나, 본 퍼즐은 이를 전제로 `learnerRouteOnly`를 설계했으므로 exploitability는 동적 검증 필요.

### S-03: Unauthorized linking/initialization between entities

1. `AfterimageReturndata.initialize`/`linkShade`, `AfterimageTransient.linkWake`는 external이며 명시적 owner 체크가 없음
2. 이론상 제3자가 먼저 호출하면 잘못된 연결을 고정할 수 있음 (one-time set)
3. 하지만 실제 배포 경로에서 `AfterimageFactory.deploy`가 같은 트랜잭션 내에 `new -> initialize -> link -> bind`를 연속 실행
4. 외부 경쟁 트랜잭션이 개입할 타이밍이 없어 일반적인 race path는 단절됨

Asset impact:
- 모듈 간 coupling 상태 오염 가능성(이론)

Evidence:
- `source/AfterimageReturndata.sol:46-53`, `source/AfterimageReturndata.sol:65-68`, `source/AfterimageTransient.sol:41-44`, `source/AfterimageFactory.sol:22-32`

Static verdict:
- 코드 표면상 약점은 있으나 배포 순서 제약으로 악용 경로가 막힐 가능성 큼.

### S-04: Control/Status conflict to force `routeAnchor != 0`

1. `solve()`는 결국 `AfterimageBundle.routeAnchor(learner) != 0`을 요구
2. `routeAnchor`는 `_entry/_participant/_returndata/_transient/_coupling` 다섯 조건을 모두 만족해야 함
3. 각 조건은 wake/shade 상태머신의 다수 필드 일치와 교차 일관성(`usher`, marks, hash, size, successMask)을 동시에 요구
4. 단일 상태 플래그 조작만으로는 검증 우회가 어렵고, 각 단계별 receipt/ticket/memo 계산식이 누적 상태를 포함함

Asset impact:
- solve gate (`routeAnchor`) 우회 시 challenge clear

Evidence:
- `source/AfterimageTransit.sol:41-46`, `source/AfterimageBundle.sol:21-129`, `source/AfterimageReturndata.sol:70-192`, `source/AfterimageTransient.sol:46-174`

Static verdict:
- 현재 정적 분석만으로 우회 경로 확인 실패. 동적 테스트 필요.

### S-05: Trust boundary crossing via contract-mediated caller

1. `learnerRouteOnly`는 EOA 직호출을 금지하고 오히려 컨트랙트 caller를 요구
2. 각 모듈은 최초 `msg.sender`를 `usher`로 고정
3. 공격자 제어 컨트랙트를 usher로 사용하면 trusted route 상태(`usher`, `ribbonRoute`)를 주도 가능
4. 다만 두 모듈 모두 동일 usher와 정확한 상태 전이를 요구하므로, 단순 임의 호출로는 solve 조건까지 연결되지 않음

Asset impact:
- route-state trust zone에 attacker-controlled contract가 진입

Evidence:
- `source/AfterimageRoute.sol:24-26`, `source/AfterimageReturndata.sol:231-238`, `source/AfterimageTransient.sol:176-183`, `source/AfterimageBundle.sol:47-56`

Static verdict:
- trust-boundary crossing 성격은 확인됨. exploit 여부는 시퀀스 재현 결과 필요.

## Dead Ends

### D-01: Oracle direct tampering

Reason:
- oracle 함수는 `boundLab[msg.sender]` 제한으로 외부 임의 caller 차단.

Evidence:
- `source/AfterimageOracle.sol:21-22`, `source/AfterimageOracle.sol:53-59`

### D-02: Direct call to `relayBounce`

Reason:
- `relayBounce`는 `msg.sender == address(this)` 강제. 외부 직접 진입 불가.

Evidence:
- `source/AfterimageReturndata.sol:194-196`

### D-03: 상태 우회형 단축 solve

Reason:
- `solve()` 전에 `registered && initialized` 선행 조건 필요.
- `_verify`는 learner별 bundle 주소와 component 존재를 확인 후 `routeAnchor` 다중 검증 수행.

Evidence:
- `source/BaseChallenge.sol:42-45`, `source/AfterimageTransit.sol:42-50`, `source/AfterimageBundle.sol:21-38`

## Static Analysis Conclusion

- 시나리오 S-01~S-05 모두 엔트리포인트 기준으로 경로 추적 완료.
- 정적 관점에서 보안 냄새(`tx.origin`, 초기화/링크 surface)는 존재하지만, 실제 exploitability는 배포 순서 제약과 다중 상태교차 검증 때문에 즉시 확정되지 않음.
- 다음 단계(Phase 2b)에서는 최소 호출 시퀀스 기반 `forge test`로 TP/FP를 분리해야 함.
