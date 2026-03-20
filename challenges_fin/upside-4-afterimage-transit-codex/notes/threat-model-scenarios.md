# Threat Model & Scenarios: upside-4-afterimage-transit

## 6-Axis Classification

### Actor

- Actor: Learner EOA (attacker)
  - Privilege: 초기 권한 없음, `register()` 이후 learner/challenger 컨텍스트 획득
  - Evidence: source/Challenge.sol:9-15, source/BaseChallenge.sol:21-28
- Actor: Usher Contract (learner가 호출하는 중간 컨트랙트)
  - Privilege: `learnerRouteOnly` 경로를 통과해 wake/shade 모듈 함수 실행
  - Evidence: source/AfterimageRoute.sol:22-26
- Actor: Factory deploy caller (임의 EOA/컨트랙트)
  - Privilege: `AfterimageFactory.deploy(...)` 호출 가능
  - Evidence: source/AfterimageFactory.sol:18-21
- Actor: Oracle controller (=Factory)
  - Privilege: `bindLab` 수행 가능
  - Evidence: source/AfterimageOracle.sol:12-17, source/AfterimageFactory.sol:30-31

### Entity

- Entity: `Challenge`
  - Role: 챌린지 진입점, `challenger` 1회 고정, 최종 solved 상태 노출
  - Boundary: `register()`는 `challenger == 0`만 검사
  - Evidence: source/Challenge.sol:9-19
- Entity: `BaseChallenge`
  - Role: register/initialize/solve 수명주기
  - Boundary: learner 식별에 `tx.origin` 사용
  - Evidence: source/BaseChallenge.sol:21-51
- Entity: `AfterimageTransit`
  - Role: learner별 모듈 배포 주소 저장 및 `_verify` 연결
  - Boundary: 외부에서 직접 매핑 수정 불가
  - Evidence: source/AfterimageTransit.sol:34-46
- Entity: `AfterimageBundle`
  - Role: routeAnchor 복합 검증기
  - Boundary: view only, 누구나 조회 가능
  - Evidence: source/AfterimageBundle.sol:21-129
- Entity: `AfterimageReturndata` / `AfterimageTransient`
  - Role: 퍼즐 핵심 상태머신 (wake/shade)
  - Boundary: `learnerRouteOnly` + operator(usher) 고정
  - Evidence: source/AfterimageReturndata.sol:70-238, source/AfterimageTransient.sol:46-183
- Entity: `AfterimageHarness`
  - Role: transient storage 관찰 보조
  - Boundary: `draftOpen()`은 observer(Transient)만 호출 가능
  - Evidence: source/AfterimageHarness.sol:38-40

### Asset

- Asset: `solvedByLearner[challenger]`
  - Impact: 챌린지 solve 성립
  - Evidence: source/Challenge.sol:17-19, source/BaseChallenge.sol:45-50
- Asset: learner별 module binding (`bundleByLearner`, `returndataByLearner`, `transientByLearner`)
  - Impact: `_verify` 대상 결정
  - Evidence: source/AfterimageTransit.sol:14-16, source/AfterimageTransit.sol:34-39
- Asset: wake/shade의 `usher` 및 `ribbonRoute` 상태
  - Impact: participant/coupling anchor 성립 여부
  - Evidence: source/AfterimageReturndata.sol:231-235, source/AfterimageTransient.sol:176-180, source/AfterimageBundle.sol:47-56
- Asset: `routeAnchor(...)` non-zero 결과
  - Impact: `_verify` 통과의 직접 조건
  - Evidence: source/AfterimageTransit.sol:41-46, source/AfterimageBundle.sol:21-38

### Flow

- Flow: Registration/Initialization
  - `EOA -> Challenge.register() -> BaseChallenge.registerLearner()/initializeLearner() -> AfterimageFactory.deploy() -> wake/shade/bundle 배포`
  - Evidence: source/Challenge.sol:9-15, source/BaseChallenge.sol:21-35, source/AfterimageFactory.sol:22-36
- Flow: Wake sequence
  - `liftVeil -> tasteWake -> windSpool -> sipSpool -> lacquerSpool`
  - Evidence: source/AfterimageReturndata.sol:70-192
- Flow: Shade sequence
  - `tieRibbon -> pressGlass -> echoGlass -> pinLantern -> snuffLantern -> nameNight`
  - Evidence: source/AfterimageTransient.sol:46-174
- Flow: Final verification
  - `EOA -> solve() -> _verify() -> routeAnchor(learner)`
  - Evidence: source/BaseChallenge.sol:40-51, source/AfterimageTransit.sol:41-46

### Status

- Status: `challenger` (Challenge)
  - Transition: zero -> first tx.origin only once
  - Evidence: source/Challenge.sol:10-12
- Status: `initialized[learner]` (BaseChallenge)
  - Transition: false -> true on first `initializeLearner`
  - Evidence: source/BaseChallenge.sol:30-35
- Status: `routeInitialized` (AfterimageRoute)
  - Transition: false -> true once, 이후 재초기화 불가
  - Evidence: source/AfterimageRoute.sol:16-20
- Status: `successMask` / `nonce` / marks (Transient)
  - Transition: 호출 시퀀스에 따라 누적
  - Evidence: source/AfterimageTransient.sol:75-173
- Status: `sawCapRevert`, `copiedReturndataHash`, `lacquerMark` (Returndata)
  - Transition: wake 시퀀스에서만 설정
  - Evidence: source/AfterimageReturndata.sol:98-188

### Control

- Control: `LearnerNotRegistered`, `ChallengeNotInitialized` 보호
  - Evidence: source/BaseChallenge.sol:28-29, source/BaseChallenge.sol:42-43
- Control: `learnerRouteOnly` (tx.origin + contract caller 강제)
  - Evidence: source/AfterimageRoute.sol:22-26
- Control: operator(usher) 불변성 (`OperatorMismatch`)
  - Evidence: source/AfterimageReturndata.sol:231-238, source/AfterimageTransient.sol:176-183
- Control: Oracle caller 제한 (`boundLab`)
  - Evidence: source/AfterimageOracle.sol:21-22, source/AfterimageOracle.sol:53-59
- Control: Bundle의 다중 앵커 교차검증
  - Evidence: source/AfterimageBundle.sol:58-129

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | Challenge | external | challenger 1회 설정 + register/initialize 트리거 |
| `isSolved()` | Challenge | external view | 최종 solve 조회 |
| `registerLearner()` | BaseChallenge | external | learner=tx.origin 등록 |
| `initializeLearner()` | BaseChallenge | external | learner 모듈 배포/시드 세팅 |
| `solve()` | BaseChallenge | external | `_verify` 통과 시 solved=true |
| `targetAddress()` | AfterimageTransit | external view | 정보성 |
| `deploy(address,bytes32)` | AfterimageFactory | external | 누구나 모듈 세트 생성 가능 |
| `components()` | AfterimageBundle | external view | 모듈 주소 조회 |
| `routeAnchor(address)` | AfterimageBundle | external view | solve 핵심 검증 함수 |
| `initialize(...)` | AfterimageReturndata | external | route 초기화 + seed/cap 세팅 |
| `linkShade(address)` | AfterimageReturndata | external | shade 1회 연결 |
| `liftVeil(...)` | AfterimageReturndata | external | wake 1단계 |
| `tasteWake(...)` | AfterimageReturndata | external | wake 2단계 (oversize cap-revert 관찰) |
| `windSpool(...)` | AfterimageReturndata | external | wake 3단계 |
| `sipSpool(bytes32)` | AfterimageReturndata | external | wake 4단계 |
| `lacquerSpool(bytes32)` | AfterimageReturndata | external | wake 5단계 |
| `relayBounce(uint8,uint256)` | AfterimageReturndata | external | self-call 전용 경로 |
| `linkWake(address)` | AfterimageTransient | external | wake 1회 연결 |
| `tieRibbon(...)` | AfterimageTransient | external | shade 1단계 |
| `pressGlass(bytes32)` | AfterimageTransient | external | shade 2단계 |
| `echoGlass(...)` | AfterimageTransient | external | shade 3단계 |
| `pinLantern(...)` | AfterimageTransient | external | shade 4단계 |
| `snuffLantern(bytes32)` | AfterimageTransient | external | shade 5단계 |
| `nameNight(bytes32)` | AfterimageTransient | external | shade 6단계 |
| `bindLab(address)` | OracleBounded/Oversize | external | controller(Factory)만 가능 |
| `blobWords(uint256,bytes32)` | OracleBounded/Oversize | external view | boundLab만 가능 |
| `fingerprint(uint256,bytes32)` | OracleOversize | external view | boundLab만 가능 |
| `openDraft()` | AfterimageHarness | external | transient storage set |
| `openThenAbort()` | AfterimageHarness | external | set 후 revert |
| `openThenSettle()` | AfterimageHarness | external | set->clear |
| `clearDraft()` | AfterimageHarness | external | transient storage clear |
| `draftOpen()` | AfterimageHarness | external view | observer(Transient)만 가능 |

## Scenario Candidates

### S-01 (Pattern 01: Actor -> Entity -> Asset)

Due to first-caller registration lock (`challenger == address(0)` only), an unauthorized early actor can act on `Challenge.register()` via entrypoint `Challenge.register()` and impact `solvedByLearner[challenger]` ownership by permanently binding the challenge to their `tx.origin`.

- EntryPoint: `Challenge.register()`
- Evidence: source/Challenge.sol:9-12
- Status: Candidate (CTF 문맥에서는 의도된 규칙일 수 있어 FP 가능성 높음)

### S-02 (Pattern 02: Privilege Separation Violation)

Due to `tx.origin`-based identity in lifecycle functions, an unprivileged intermediary contract can perform actions reserved for the learner identity via entrypoint `BaseChallenge.solve()` when a learner EOA is induced to originate the transaction, impacting learner-scoped solve state.

- EntryPoint: `BaseChallenge.solve()`
- Evidence: source/BaseChallenge.sol:40-43
- Status: Candidate (실제 악용성은 피싱/유도 전제 필요)

### S-03 (Pattern 03: Forced Control Between Entities)

Due to one-time external link functions without caller restriction, an unauthorized actor can act on wake/shade linkage via entrypoints `AfterimageReturndata.linkShade()` and `AfterimageTransient.linkWake()` and impact inter-entity coupling state.

- EntryPoint: `AfterimageReturndata.linkShade()`, `AfterimageTransient.linkWake()`
- Evidence: source/AfterimageReturndata.sol:65-68, source/AfterimageTransient.sol:41-44
- Status: Quasi-candidate (Factory가 동일 tx에서 즉시 링크하므로 일반 경로에서는 race 어려움)

### S-04 (Pattern 04: Control/Status Conflict)

Due to control dependence on status transitions (`successMask`, `nonce`, marks), an unauthorized actor can attempt to act on final verification via entrypoint `AfterimageBundle.routeAnchor()` by forcing partial status completion and desynchronization, impacting solve gating asset `routeAnchor != 0`.

- EntryPoint: `AfterimageBundle.routeAnchor()` (검증 표면), 실질 상태 변경 진입점은 wake/shade 함수들
- Evidence: source/AfterimageBundle.sol:58-129
- Status: Candidate (현재 코드상 교차검증이 강해 우회 가능성 미확인)

### S-05 (Pattern 05: Trust Boundary Crossing)

Due to acceptance of contract-mediated calls as trusted operator identity, an attacker-controlled contract can act on trusted module state via entrypoints guarded by `learnerRouteOnly` and impact usher-bound route state (`usher`, `ribbonRoute`, marks).

- EntryPoint: `liftVeil/tieRibbon/...` (learnerRouteOnly 함수 전반)
- Evidence: source/AfterimageRoute.sol:22-26, source/AfterimageReturndata.sol:231-235, source/AfterimageTransient.sol:176-180
- Status: Candidate (설계 의도 가능성이 있으므로 FP/TP는 Phase 2 필요)

## Quarantine

### Q-01 — Oracle 직접 오염 시나리오

- Issue: 공격자가 Oracle 결과를 임의로 조작해 wake 검증을 우회할 수 있는지
- Reason for quarantine: `blobWords/fingerprint`는 `boundLab[msg.sender]` 제어로 외부 직접 호출 경로가 차단됨
- Evidence: source/AfterimageOracle.sol:21-22, source/AfterimageOracle.sol:53-59
- Revisit if: `boundLab` 오염 또는 `msg.sender` 위장 가능한 새로운 EntryPoint가 발견될 때

### Q-02 — `relayBounce` 직접 악용 시나리오

- Issue: 외부 호출로 `relayBounce`를 직접 실행해 상태를 비정상 진전시킬 수 있는지
- Reason for quarantine: `msg.sender == address(this)` 강제 조건으로 외부 직접 진입 불가
- Evidence: source/AfterimageReturndata.sol:194-196
- Revisit if: self-call context를 강제할 우회 경로가 발견될 때
