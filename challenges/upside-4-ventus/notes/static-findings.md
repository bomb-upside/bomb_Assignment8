# Static Analysis Findings: upside-4-ventus

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | `register()`, `registerLearner()`, `initializeLearner()`, `solve()` | `Challenge`, `BaseChallenge` | Identity/authorization이 `msg.sender`가 아닌 `tx.origin` 기반이라 중간 계약(confused deputy) 경유 호출 허용 | `Challenge.sol:21`; `BaseChallenge.sol:22,27,41` | S-02, S-05 | Candidate |
| 2 | `beginProgramDraft(...)` 등 `_activeLearner()` 경로 전체 | `VentusProgramArena` | learner 권한 경계가 `tx.origin`에 고정되어 피싱형 위임 호출로 learner 상태를 제3자 계약이 변형 가능 | `VentusProgramArena.sol:288-792`, `896-900` | S-02, S-05 | Candidate |
| 3 | `register()` | `Challenge` | 전역 단일 등록(once-only)으로 challenger 선점 가능; 공유 인스턴스면 DoS/ownership capture 리스크 | `Challenge.sol:12-21`, `30-33` | S-04 | Candidate (Env-dependent) |
| 4 | `commitProgramDraft()` + `swap()` | `VentusProgramArena`, `VentusRouter` | programmable order가 learner에 의해 재작성 가능하고, curve/fee 조합상 12 `vIN` 예산으로 300+ `vOUT` 획득 경로 존재(경제 파라미터 취약 구성) | `VentusProgramArena.sol:52-57`, `464-492`, `818-822`; `VentusRouter.sol:203-206`, `475-498` | S-01, S-03 | Candidate (Likely intended challenge path) |
| 5 | `ventusNoiseTick_31c9`, `ventusNoiseWipe_31c9` | `VentusProgramArena` | 의미 없는 상태를 외부가 조작 가능(노이즈 surface). 현재 `_verify` 경로에는 미사용 | `VentusProgramArena.sol:1364-1377`, `802-815` | (Additional) | Low / Informational |

## Entry Point List

| Function | Contract | Visibility | External Calls | Access Control | State Changes |
|----------|----------|------------|----------------|----------------|---------------|
| `register()` | Challenge | external | yes (`this.registerLearner`, `this.initializeLearner`) | `notRegisteredYet` | `challengeRegistered`, `challenger` set |
| `isSolved()` | Challenge | external view | no | requires `challenger != 0` | none |
| `registerLearner()` | BaseChallenge | external | no | none (`tx.origin`만 사용) | `registeredByLearner[tx.origin]=true` |
| `initializeLearner()` | BaseChallenge | external | yes (derived `_init`) | `registeredByLearner` check | `initialized`, `seedByLearner` set |
| `solve()` | BaseChallenge | external | yes (derived `_verify` reads) | registered/initialized check | `solvedByLearner` set 가능 |
| `isSolved(address)` | BaseChallenge | external view | no | none | none |
| `isRegistered(address)` | BaseChallenge | external view | no | none | none |
| `isInitialized(address)` | BaseChallenge | external view | no | none | none |
| `problemName()`, `problemHash()` | VentusProgramArena | public pure | no | none | none |
| `challengeInfo()` | VentusProgramArena | external view | no | none | none |
| `beginProgramDraft(uint40)` | VentusProgramArena | external | no | `_activeLearner()` | draft reset/init |
| `stageControlOpcode(uint8)` | VentusProgramArena | external | no | `_activeLearner()` + stage check | draft update |
| `stageControlToken(address)` | VentusProgramArena | external | no | `_activeLearner()` + stage/opcode token check | draft update |
| `stageControlTarget(uint16)` | VentusProgramArena | external | no | `_activeLearner()` + stage check | draft update |
| `commitControlSegment(bytes32)` | VentusProgramArena | external | no | `_activeLearner()` + note hash check | draft stage/trace update |
| `appendControlSegment(...)` | VentusProgramArena | external pure | no | always revert | none |
| `appendFlatFeeSegment(uint16)` | VentusProgramArena | external | no | `_activeLearner()` + stage + min fee | draft update |
| `appendProgressiveFeeSegment(uint16)` | VentusProgramArena | external | no | `_activeLearner()` + stage + min fee | draft update |
| `appendProtocolFeeSegment(uint16)` | VentusProgramArena | external | no | `_activeLearner()` + stage + min fee | draft update |
| `appendSaltSegment(bytes8)` | VentusProgramArena | external | no | `_activeLearner()` + stage | draft update |
| `appendSwapSegment()` | VentusProgramArena | external | no | `_activeLearner()` + stage | draft update |
| `commitProgramDraft()` | VentusProgramArena | external | yes (`router.setOrderProgram` via makerActor.exec) | `_activeLearner()` + stage + program validation | program hash/draft flags update |
| `attestProgramDraft(bytes32)` | VentusProgramArena | external | no | `_activeLearner()` + witness check | witness 저장 |
| `armExecutionWindow(bytes32)` | VentusProgramArena | external | no | `_activeLearner()` + attested + witness check | arm witness 저장 |
| `openExecutionWindow(uint256)` | VentusProgramArena | external | yes (router `programHashByOrder` view) | `_activeLearner()` + order/hash/witness checks | execution window open/reset |
| `stageExecutionSlice(uint256,bytes32)` | VentusProgramArena | external | no | `_activeLearner()` + note hash check | slice stage digest 저장 |
| `executeExecutionSlice(uint256)` | VentusProgramArena | external | yes (`tokenIn.transferFrom`, `router.swap`) | `_activeLearner()` + staged digest + budget checks | pending checkpoint fields set |
| `executionCheckpointHint()` | VentusProgramArena | external view | no | none (`tx.origin` 기반 조회) | none |
| `executionCheckpointContext()` | VentusProgramArena | external view | no | none (`tx.origin` 기반 조회) | none |
| `checkpointExecution(bytes32)` | VentusProgramArena | external | no | `_activeLearner()` + witness check | spent/received/sliceCount/anchor 갱신 |
| `preFinalizeExecutionWindow(bytes32)` | VentusProgramArena | external | no | `_activeLearner()` + min checkpoints + witness check | preFinalize witness 저장 |
| `finalizeExecutionWindow()` | VentusProgramArena | external | yes (`tokenOut.transfer`) | `_activeLearner()` + preFinalize 일치 | `open=false`, `finalized=true` |
| `sealExecutionWindow(bytes32)` | VentusProgramArena | external | no | finalized 상태 + seal witness check | execution seal 저장 |
| `ventusNoiseTick_31c9(uint256)` | VentusProgramArena | external | no | none | noise mapping 증가/갱신 |
| `ventusNoiseWipe_31c9()` | VentusProgramArena | external | no | none | noise mapping 삭제 |
| `createOrder(...)` | VentusRouter | external | no | config validation only | `orders`, `nextOrderId`, hash set |
| `setOrderProgram(...)` | VentusRouter | external | no | `msg.sender == order.maker` | `order.program`, hash 갱신 |
| `setOrderActive(...)` | VentusRouter | external | no | `msg.sender == order.maker` | `order.active` 갱신 |
| `getOrderProgram(uint256)` | VentusRouter | external view | no | valid order only | none |
| `swap(uint256,uint256)` | VentusRouter | external | yes (`vault.pull` or token `transferFrom`) | active/valid order + replay checks | filled/protocolFee 통계 갱신 |
| `ship(...)` | VentusVault | external | no | none (caller가 maker) | slot amount/active set |
| `dock(...)` | VentusVault | external | no | none | slot active=false |
| `safeBalance(...)` | VentusVault | external view | no | none | none |
| `pull(...)` | VentusVault | external | yes (`token.transferFrom`) | slot key = `[maker][msg.sender][strategy][token]` + balance check | slot amount 감소 |
| `push(...)` | VentusVault | external | yes (`token.transferFrom`) | target slot active 필요 | slot amount 증가 |
| `balanceOf`, `allowance` | VentusToken | external view | no | none | none |
| `transfer`, `approve`, `transferFrom` | VentusToken | external | no callback | allowance/balance checks | balances/allowances 갱신 |
| `mint(address,uint256)` | VentusToken | external | no | `msg.sender == owner` | totalSupply, balance 증가 |
| `exec(address,bytes)` | VentusMaker | external | yes (`target.call`) | `onlyController` | none |

## Vulnerability Class Checklist

| Class | Result | Notes |
|------|--------|-------|
| Access Control | Present (risk) | `tx.origin` 기반 권한 식별 다수 (`Challenge`, `BaseChallenge`, `VentusProgramArena`) |
| Reentrancy | Mostly absent / low | 상태-외부호출 순서가 일부 존재하나(예: `Router.swap`), 사용 토큰이 콜백 없는 `VentusToken` |
| Arithmetic | Controlled | Solidity 0.8 checked arithmetic, 일부 `unchecked`는 선행 검증 하에 사용 |
| Oracle / Price | N/A (internal curve) | 외부 오라클 없음, 내부 수식 `xycAmountOut` 사용 |
| Signature / Permit | N/A | ECDSA/permit 사용 없음 |
| Flash Loan | Unclear/low | 외부 대출 훅 없음, but 경제 조작은 주문 파라미터에 의존 |
| Delegatecall / Proxy | Absent | delegatecall/proxy 경로 없음 |
| ERC20 Quirks | Partial risk | fee-on-transfer/rebasing 대응 로직 없음(현재 토큰은 단순 ERC20 구현) |
| Storage | Absent | 업그레이드/충돌 구조 없음 |
| Randomness / Ordering | Present (ordering) | `register()` 선점 및 tx ordering 민감성 |
| Trust Assumptions | Present | `Router`는 `Vault` slot/allowance를 신뢰, `ProgramArena`는 witness 계산 일치에 의존 |

## End-to-End Path Traces

### S-01: Learner가 programmable order를 재작성해 maker `vOUT`에 도달
Path:
1. Learner calls `Challenge.register()`.
   - `challenger = tx.origin` set; self-call로 `registerLearner`, `initializeLearner` 실행.
   - Evidence: `Challenge.sol:19-25`, `BaseChallenge.sol:21-38`.
2. Learner completes draft stages and calls `commitProgramDraft()`.
   - `_assembleProgram` + `_validateProgram` 통과 후 `router.setOrderProgram(programmableOrderId, program)` 호출.
   - Evidence: `VentusProgramArena.sol:464-478`, `945-990`, `1198-1288`.
3. Learner opens execution window and executes slices.
   - `executeExecutionSlice` -> `router.swap`.
   - `swap` 내부에서 `vault.pull`로 maker `vOUT` 출금 후 taker에게 전달.
   - Evidence: `VentusProgramArena.sol:593-629`, `VentusRouter.sol:217`, `230-247`, `VentusVault.sol:81-102`.
4. Finalize and solve.
   - `finalizeExecutionWindow`에서 learner에게 누적 `vOUT` 지급.
   - `solve()`에서 `_verifyA..I` 만족 시 solved.
   - Evidence: `VentusProgramArena.sol:744-775`, `802-890`; `BaseChallenge.sol:40-47`.
Static conclusion: 경로 완결 가능. 경제 파라미터가 의도적으로 solvable하게 구성된 것으로 보임.

### S-02: `tx.origin` 기반 권한 분리 위반 (중간 계약 경유)
Path:
1. Victim EOA가 attacker contract를 호출.
2. attacker contract가 `beginProgramDraft` 등 learner 함수를 대신 호출.
3. `_activeLearner()`는 `tx.origin`(victim) 기준으로 통과하여 victim 상태가 변경됨.
Evidence: `VentusProgramArena.sol:288-316`, `896-900`; `BaseChallenge.sol:22,27,41`.
Static conclusion: 상태 변형/그리핑 경로는 성립. 다만 attacker가 직접 자산을 수취하는 경로는 별도 검증 필요.

### S-03: Router -> Vault 강제 제어 경로
Path:
1. Caller invokes `swap(orderId, fills)` on active order.
2. VM 실행 결과 `amountOut` 계산 후 `vault.pull(...)`로 maker 자산 출금 시도.
3. 이후 `tokenIn.transferFrom(msg.sender, maker, amountIn)` 수행.
Evidence: `VentusRouter.sol:193-218`, `230-247`, `260-268`.
Static conclusion: Vault outflow 경로는 존재. 단, `tokenIn` 지급 실패 시 전체 tx revert이므로 무대가 free-drain은 정적으로 차단됨.

### S-04: 단일 등록 상태 충돌
Path:
1. 최초 호출자가 `register()` 실행 -> `challengeRegistered=true`, `challenger=tx.origin`.
2. 후속 호출자는 `notRegisteredYet`에서 revert.
Evidence: `Challenge.sol:12-21`.
Static conclusion: 공유 인스턴스 운영 시 선점 DoS 성립 가능. 사용자별 인스턴스면 영향 낮음.

### S-05: 신뢰 경계 교차 (외부 note/witness 입력)
Path:
1. 공격자 계약이 learner 경로 함수(`stageExecutionSlice`, `checkpointExecution`, `preFinalize`, `seal`)를 호출.
2. 각 함수는 expected hash와 입력 witness/note를 비교.
Evidence: `VentusProgramArena.sol:642-648`, `701-704`, `736-738`, `786-788`.
Static conclusion: 임의 위조 입력은 차단되지만, `tx.origin` 모델로 인해 learner 본인 origin 하의 위임 호출은 차단되지 않음.

## Dead Ends

### D-01 — Unauthorized order program overwrite via Router direct call
Reason: `setOrderProgram`은 `msg.sender == order.maker` 필수.
Evidence: `VentusRouter.sol:166-168`.

### D-02 — Vault에서 maker 자산 임의 pull
Reason: 슬롯 키가 `[maker][msg.sender][strategy][token]`이며 해당 app 슬롯이 활성+충분해야 함.
Evidence: `VentusVault.sol:88-94`.

### D-03 — Free-drain by taking output before paying input in `swap`
Reason: `_transferIn` 실패 시 transaction 전체 revert되어 `_transferOut` 효과도 롤백.
Evidence: `VentusRouter.sol:217-218`, `260-268`.

### D-04 — Reentrancy through token callbacks
Reason: challenge 토큰 구현(`VentusToken`)은 외부 callback hook 없음.
Evidence: `VentusToken.sol:44-90`.

## Reachability to `isSolved()`
- Reachable path exists statically:
  `register()` -> draft/commit -> execution slices + checkpoints -> prefinalize/finalize/seal -> `solve()` -> `Challenge.isSolved()`.
- Evidence: `Challenge.sol:19-33`; `BaseChallenge.sol:40-50`; `VentusProgramArena.sol:288-890`.
