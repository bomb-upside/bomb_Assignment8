# Threat Model & Scenarios: upside-4-ventus

## 6-Axis Classification

### Actor
- Actor: Learner EOA (`tx.origin` 기반)
  Privilege: 등록/초기화 후 ProgramArena 상태 전이 가능
  Evidence: `BaseChallenge.sol:21-43`, `VentusProgramArena.sol:896-900`

- Actor: 임의 외부 사용자(미등록 EOA)
  Privilege: 공개 함수 호출, 단 `_activeLearner()` 경로는 실패
  Evidence: `VentusProgramArena.sol:288-792`, `896-900`

- Actor: Maker actor (`VentusMaker`)
  Privilege: 컨트롤러(Arena) 지시에 따라 임의 target.call 실행
  Evidence: `VentusMaker.sol:8-23`

- Actor: Arena 컨트랙트(시스템 컨트롤러)
  Privilege: token mint owner, maker controller, 주문 생성/수정 orchestrator
  Evidence: `VentusProgramArena.sol:199-205`, `471-478`, `1325-1362`

- Actor: Router taker (swap 호출자)
  Privilege: 활성 주문에 대해 `swap` 실행 가능
  Evidence: `VentusRouter.sol:193-228`

### Entity
- Entity: `Challenge`
  Role: 챌린지 등록과 최종 solved 조회
  Boundary: `register`는 전역 1회 제한
  Evidence: `Challenge.sol:12-33`

- Entity: `BaseChallenge`
  Role: learner 상태 저장 및 `solve()` 게이트
  Boundary: learner 식별이 `tx.origin` 고정
  Evidence: `BaseChallenge.sol:10-13`, `21-51`

- Entity: `VentusProgramArena`
  Role: 문제 핵심 로직(프로그램 작성/검증/실행/검증)
  Boundary: 대부분 함수가 `_activeLearner()` 선행
  Evidence: `VentusProgramArena.sol:288-792`, `896-900`, `1198-1288`

- Entity: `VentusRouter`
  Role: VM 기반 가격/수수료 계산 후 토큰 이동
  Boundary: 주문 maker 권한 검증(`setOrderProgram`, `setOrderActive`)
  Evidence: `VentusRouter.sol:164-183`, `193-218`, `271-393`

- Entity: `VentusVault`
  Role: maker/app/strategy/token 단위 virtual slot 관리
  Boundary: slot key에 `msg.sender`(app) 포함
  Evidence: `VentusVault.sol:20-21`, `53-63`, `81-102`

- Entity: `VentusToken` (`vIN`, `vOUT`)
  Role: 입력/출력 토큰
  Boundary: `mint`는 owner만 가능
  Evidence: `VentusToken.sol:21`, `69-76`

### Asset
- Asset: `solvedByLearner[challenger]` 상태(최종 플래그 획득 조건)
  Impact: `Challenge.isSolved()` 결과 직접 결정
  Evidence: `Challenge.sol:30-33`, `BaseChallenge.sol:11`, `45-50`

- Asset: learner `vIN` 예산(12 ether)
  Impact: 실행 가능한 fills 총량 제한
  Evidence: `VentusProgramArena.sol:52`, `616-621`, `794-799`

- Asset: maker `vOUT` 재고 및 router order의 가상 출금 슬롯
  Impact: learner가 획득할 `vOUT` 원천
  Evidence: `VentusProgramArena.sol:54`, `212`, `244-253`; `VentusRouter.sol:230-247`; `VentusVault.sol:53-63`, `81-102`

- Asset: learner별 program hash / witness 체인
  Impact: execution/finalize/seal 유효성 결정
  Evidence: `VentusProgramArena.sol:488-490`, `506-535`, `701-704`, `736-740`, `786-791`, `999-1173`

### Flow
- Flow: `register()` -> `registerLearner()` -> `initializeLearner()` -> `_init()`
  Asset affected: learner 등록 상태, 초기 `vIN` 지급
  Evidence: `Challenge.sol:19-25`; `BaseChallenge.sol:21-38`; `VentusProgramArena.sol:794-799`

- Flow: draft 단계 함수들 -> `commitProgramDraft()` -> `router.setOrderProgram(...)`
  Asset affected: programmable order VM program
  Evidence: `VentusProgramArena.sol:288-492`; `VentusRouter.sol:164-176`

- Flow: `stageExecutionSlice()` -> `executeExecutionSlice()` -> `router.swap()` -> `checkpointExecution()`
  Asset affected: learner spent/received 집계, order filledOut 누적
  Evidence: `VentusProgramArena.sol:631-722`; `VentusRouter.sol:203-218`

- Flow: `preFinalizeExecutionWindow()` -> `finalizeExecutionWindow()` -> `sealExecutionWindow()` -> `solve()`
  Asset affected: window finalized/sealed 상태, solvedByLearner
  Evidence: `VentusProgramArena.sol:724-792`; `BaseChallenge.sol:40-50`

### Status
- Status: challenge 전역 등록 상태(`challengeRegistered`)는 단 한 번만 `false -> true`
  Evidence: `Challenge.sol:8`, `12-21`

- Status: learner lifecycle = registered/initialized/solved
  Evidence: `BaseChallenge.sol:10-13`, `21-47`

- Status: Program draft stage machine (`_DRAFT_*`) 순서 강제
  Evidence: `VentusProgramArena.sol:80-92`, `321`, `336`, `352`, `369`, `393`, `409`, `425`, `441`, `456`, `467`

- Status: Execution window state (`open/pendingCheckpoint/finalized/sliceCount`)
  Evidence: `VentusProgramArena.sol:109-120`, `568-579`, `599-600`, `698-699`, `730-733`, `766-767`

### Control
- Control: `_activeLearner()`가 등록+초기화 검증
  Evidence: `VentusProgramArena.sol:896-900`

- Control: 드래프트 단계별 require/revert 및 fee 최저치
  Evidence: `VentusProgramArena.sol:321`, `336`, `352`, `369`, `394`, `410`, `426`, `937-943`

- Control: 프로그램 정적 검증(필수 opcode, deadline, jump 범위, control opcode)
  Evidence: `VentusProgramArena.sol:469-470`, `1198-1288`

- Control: witness 무결성 검증(draft/arm/slice/checkpoint/prefinalize/seal)
  Evidence: `VentusProgramArena.sol:506-531`, `642-652`, `701-704`, `736-738`, `755-763`, `786-788`

- Control: Router maker 권한 검증
  Evidence: `VentusRouter.sol:166-168`, `180-182`

- Control: Vault slot app 경계 및 잔액 검사
  Evidence: `VentusVault.sol:88-94`, `111-113`

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | `Challenge` | external | 전역 1회 등록, `challenger=tx.origin` 설정 (`Challenge.sol:19-21`) |
| `isSolved()` | `Challenge` | external view | `solvedByLearner[challenger]` 조회 (`Challenge.sol:30-33`) |
| `registerLearner()` | `BaseChallenge` | external | `tx.origin` learner 등록 (`BaseChallenge.sol:21-24`) |
| `initializeLearner()` | `BaseChallenge` | external | 등록 learner만 seed/init (`BaseChallenge.sol:26-38`) |
| `solve()` | `BaseChallenge` | external | `_verify` 통과 시 solved 설정 (`BaseChallenge.sol:40-47`) |
| `isSolved(address)` | `BaseChallenge` | external view | learner solved 조회 (`BaseChallenge.sol:53-55`) |
| `isRegistered(address)` | `BaseChallenge` | external view | learner 등록 조회 (`BaseChallenge.sol:57-59`) |
| `isInitialized(address)` | `BaseChallenge` | external view | learner 초기화 조회 (`BaseChallenge.sol:61-63`) |
| `problemName()` / `problemHash()` | `VentusProgramArena` | public pure | 문제 식별자 반환 (`VentusProgramArena.sol:256-262`) |
| `challengeInfo()` | `VentusProgramArena` | external view | 핵심 주소/주문ID 공개 (`VentusProgramArena.sol:264-285`) |
| `beginProgramDraft(uint40)` | `VentusProgramArena` | external | draft 시작 (`VentusProgramArena.sol:288-316`) |
| `stageControlOpcode(uint8)` | `VentusProgramArena` | external | control opcode stage (`VentusProgramArena.sol:318-331`) |
| `stageControlToken(address)` | `VentusProgramArena` | external | control token stage (`VentusProgramArena.sol:333-347`) |
| `stageControlTarget(uint16)` | `VentusProgramArena` | external | jump target stage (`VentusProgramArena.sol:349-362`) |
| `commitControlSegment(bytes32)` | `VentusProgramArena` | external | control note 검증/반영 (`VentusProgramArena.sol:364-384`) |
| `appendControlSegment(...)` | `VentusProgramArena` | external pure | legacy path 강제 비활성 (`VentusProgramArena.sol:386-388`) |
| `appendFlatFeeSegment(uint16)` | `VentusProgramArena` | external | flat fee stage (`VentusProgramArena.sol:390-404`) |
| `appendProgressiveFeeSegment(uint16)` | `VentusProgramArena` | external | progressive fee stage (`VentusProgramArena.sol:406-420`) |
| `appendProtocolFeeSegment(uint16)` | `VentusProgramArena` | external | protocol fee stage (`VentusProgramArena.sol:422-436`) |
| `appendSaltSegment(bytes8)` | `VentusProgramArena` | external | salt stage (`VentusProgramArena.sol:438-451`) |
| `appendSwapSegment()` | `VentusProgramArena` | external | swap opcode stage (`VentusProgramArena.sol:453-462`) |
| `commitProgramDraft()` | `VentusProgramArena` | external | assembled program으로 주문 업데이트 (`VentusProgramArena.sol:464-492`) |
| `attestProgramDraft(bytes32)` | `VentusProgramArena` | external | draft witness attest (`VentusProgramArena.sol:494-513`) |
| `armExecutionWindow(bytes32)` | `VentusProgramArena` | external | execution arm witness 저장 (`VentusProgramArena.sol:515-535`) |
| `openExecutionWindow(uint256)` | `VentusProgramArena` | external | 실행 윈도우 오픈 (`VentusProgramArena.sol:537-591`) |
| `stageExecutionSlice(uint256,bytes32)` | `VentusProgramArena` | external | slice stage digest 저장 (`VentusProgramArena.sol:631-652`) |
| `executeExecutionSlice(uint256)` | `VentusProgramArena` | external | router swap 수행 + pending checkpoint (`VentusProgramArena.sol:593-629`) |
| `executionCheckpointHint()` | `VentusProgramArena` | external view | checkpoint 힌트/요약 조회 (`VentusProgramArena.sol:654-672`) |
| `executionCheckpointContext()` | `VentusProgramArena` | external view | checkpoint 컨텍스트 조회 (`VentusProgramArena.sol:674-692`) |
| `checkpointExecution(bytes32)` | `VentusProgramArena` | external | pending slice 정산 (`VentusProgramArena.sol:694-722`) |
| `preFinalizeExecutionWindow(bytes32)` | `VentusProgramArena` | external | pre-finalize witness 저장 (`VentusProgramArena.sol:724-742`) |
| `finalizeExecutionWindow()` | `VentusProgramArena` | external | window 종료 + `vOUT` 지급 (`VentusProgramArena.sol:744-775`) |
| `sealExecutionWindow(bytes32)` | `VentusProgramArena` | external | execution seal 저장 (`VentusProgramArena.sol:777-792`) |
| `ventusNoiseTick_31c9(uint256)` / `ventusNoiseWipe_31c9()` | `VentusProgramArena` | external | 검증 경로 비연결 노이즈 상태 (`VentusProgramArena.sol:1364-1377`) |
| `createOrder(...)` | `VentusRouter` | external | 새 주문 생성 (`VentusRouter.sol:107-162`) |
| `setOrderProgram(uint256,bytes)` | `VentusRouter` | external | maker만 프로그램 갱신 (`VentusRouter.sol:164-176`) |
| `setOrderActive(uint256,bool)` | `VentusRouter` | external | maker만 활성/비활성 (`VentusRouter.sol:178-183`) |
| `getOrderProgram(uint256)` | `VentusRouter` | external view | 주문 프로그램 조회 (`VentusRouter.sol:185-191`) |
| `swap(uint256,uint256)` | `VentusRouter` | external | 프로그램 실행 후 in/out 이동 (`VentusRouter.sol:193-228`) |
| `ship(...)` | `VentusVault` | external | caller maker 슬롯 활성화/수량 설정 (`VentusVault.sol:53-63`) |
| `dock(...)` | `VentusVault` | external | caller maker 슬롯 비활성 (`VentusVault.sol:65-69`) |
| `safeBalance(...)` | `VentusVault` | external view | 슬롯 amount/active 조회 (`VentusVault.sol:71-79`) |
| `pull(...)` | `VentusVault` | external | app(`msg.sender`) 슬롯 기준 maker 자산 pull (`VentusVault.sol:81-102`) |
| `push(...)` | `VentusVault` | external | 활성 슬롯으로 maker 측 적립 (`VentusVault.sol:104-120`) |
| `balanceOf/allowance` | `VentusToken` | external view | 토큰 잔액/허용량 조회 (`VentusToken.sol:36-42`) |
| `transfer/approve/transferFrom` | `VentusToken` | external | 표준 토큰 이동/승인 (`VentusToken.sol:44-67`) |
| `mint(address,uint256)` | `VentusToken` | external | owner 제한 민팅 (`VentusToken.sol:69-76`) |
| `exec(address,bytes)` | `VentusMaker` | external | controller만 arbitrary call (`VentusMaker.sol:14-23`) |
| Public state getters (auto-generated) | Multiple | public view | `Challenge.challenger/challengeRegistered`, Arena/Router/Vault의 `public` 상태변수 getter 노출 (`Challenge.sol:7-8`; `VentusProgramArena.sol:122-147`; `VentusRouter.sol:56-73`) |

## Scenario Candidates

### S-01 (Pattern 01: Actor -> Entity -> Asset)
Due to mutable programmable order logic controlled through learner draft commit, an authorized learner can act on the router order via `commitProgramDraft()` and impact maker `vOUT` reserves.
- EntryPoint: `VentusProgramArena.commitProgramDraft()` (`VentusProgramArena.sol:464-492`)
- Asset Impacted: maker-side `vOUT` inventory and learner `vOUT` gain path (`VentusProgramArena.sol:850-852`, `VentusRouter.sol:217`, `VentusVault.sol:100`)
- Status: Unverified (expected by design; exploitability depends on program constraints)

### S-02 (Pattern 02: Actor Privilege Separation Violation)
Due to identity being bound to `tx.origin` instead of `msg.sender`, an unauthorized intermediary contract can perform learner-reserved state transitions via `beginProgramDraft()` and impact learner-specific execution state.
- EntryPoint: `VentusProgramArena.beginProgramDraft(uint40)` (`VentusProgramArena.sol:288-316`, `892-900`)
- Asset Impacted: learner draft stage/witness state (`VentusProgramArena.sol:146`, `910-919`)
- Status: Unverified

### S-03 (Pattern 03: Forced Control Between Entities)
Due to `VentusRouter` trusting VM outputs and then pulling funds through `VentusVault`, an unauthorized actor can force control from Router to Vault via `swap()` and impact maker virtual slot balance.
- EntryPoint: `VentusRouter.swap(uint256,uint256)` (`VentusRouter.sol:193-218`, `230-247`)
- Asset Impacted: Vault virtual slot amount + maker `vOUT` allowance-backed outflow (`VentusVault.sol:88-101`)
- Status: Unverified (likely intended path, but upper/lower bound abuse needs validation)

### S-04 (Pattern 04: Control / Status Conflict)
Due to global one-time registration control, an unauthorized early caller can act on challenge lifecycle via `register()` and impact which learner identity is tied to final `isSolved()`.
- EntryPoint: `Challenge.register()` (`Challenge.sol:19-21`)
- Asset Impacted: `challenger` binding and final solved attribution (`Challenge.sol:7, 30-33`)
- Status: Unverified (depends on deployment model: shared vs per-user instance)

### S-05 (Pattern 05: Trust Boundary Crossing)
Due to accepting externally supplied witness/note values and caller paths from untrusted contracts, an attacker-controlled contract can inject behavior into trusted learner state progression via `stageExecutionSlice()` and impact execution checkpoint integrity.
- EntryPoint: `VentusProgramArena.stageExecutionSlice(uint256,bytes32)` (`VentusProgramArena.sol:631-652`)
- Asset Impacted: `executionSliceStageByLearner`, checkpoint progression (`VentusProgramArena.sol:141`, `623-627`, `705-717`)
- Status: Unverified

## Quarantine

### Q-01 — Reentrancy via token callback into core execution
Issue: `swap`/`pull` 경로에서 외부 토큰 호출이 있으므로 재진입 가정 가능.
Reason for quarantine: 실제 사용 토큰은 challenge 내부 `VentusToken`이며 콜백 훅이 없고 엔트리포인트 기반 재진입 경로가 코드상 확인되지 않음 (`VentusToken.sol:44-90`).
Revisit if: 외부 ERC777/콜백 토큰으로 주문 구성이 가능해지는 코드 경로가 추가 발견될 때.

### Q-02 — Proxy/upgrade storage collision
Issue: storage collision로 권한/상태 오염 가능성.
Reason for quarantine: 프록시/업그레이드 delegatecall 엔트리포인트가 없음.
Revisit if: 배포 스택(외부 프록시 래퍼)에서 delegatecall 경로가 확인될 때.
