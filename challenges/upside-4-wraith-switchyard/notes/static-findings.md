# Static Analysis Findings: upside-4-wraith-switchyard

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | `registerLearner()`, `initializeLearner()`, `solve()` | BaseChallenge | 인증 기준이 `msg.sender`가 아닌 `tx.origin` 중심 (phishing/중간자 호출 표면 확대) | `source/BaseChallenge.sol:21-43` | S-05 | Unverified (design risk) |
| 2 | `learnerRouteOnly` 적용 함수 전반 | WraithRoute + 하위 모듈 | 라우팅 권한이 call-chain origin 신뢰에 의존, contract-call 강제와 결합됨 | `source/WraithRoute.sol:18-22` | S-01, S-05 | Unverified (design risk) |
| 3 | `bindModules(...)` | WraithKernel | privileged wiring 함수에 caller ACL 부재 (`modulesBound` 1회성 잠금만 존재) | `source/WraithKernel.sol:44-51` | S-02 | Unverified (race/path dependent) |
| 4 | `pulseDelegate(...)` + `commitFrame(...)` | WraithKernel / WraithKernelHelper | `delegatecall` 기반 저장소 쓰기 경로 존재 (고정 helper에 의존) | `source/WraithKernel.sol:100-107`, `source/WraithKernel.sol:200-205` | S-03 | Unverified (currently constrained) |
| 5 | `finalizeWindow(...)` | WraithGate | `msg.sender.code.length == 0` 조건이 생성자 시점에서 충족 가능 (EOA가 아닌 계약 생성자 caller 허용) | `source/WraithGate.sol:128-130`, `source/WraithGate.sol:167-171` | S-04 | Intended mechanic |
| 6 | `register()` | Challenge | first-caller가 `challenger`를 선점하면 이후 등록 차단 (griefing/DoS 성격) | `source/Challenge.sol:9-12` | Adjacent | Unverified (depends on deployment model) |

## Entry Point List

검토 범위: `source/` 내 구현 계약의 명시적 `public/external` 함수 전체. 
참고: `public` 상태변수 auto-getter는 비즈니스 로직이 없어 표에서 제외.

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| `register` | Challenge | external | yes (`this.registerLearner`, `this.initializeLearner`) | `challenger == 0` |
| `isSolved()` | Challenge | external view | no | none |
| `registerLearner` | BaseChallenge | external | no | none (`tx.origin` identity) |
| `initializeLearner` | BaseChallenge | external | yes (`_init`) | registered check |
| `solve` | BaseChallenge | external | yes (`_verify`) | registered + initialized |
| `isSolved(address)` | BaseChallenge | external view | no | none |
| `isRegistered` | BaseChallenge | external view | no | none |
| `isInitialized` | BaseChallenge | external view | no | none |
| `problemName` | WraithSwitchyard | public pure | no | none |
| `problemHash` | WraithSwitchyard | public pure | no | none |
| `targetAddress` | WraithSwitchyard | external view | no | none |
| `components` | WraithSwitchyard | external view | no | none (`tx.origin` indexed read) |
| `deploy` | WraithFactory | external | yes (clone + initialize + bind + new) | none |
| `components` | WraithBundle | external view | no | none |
| `routeAnchor` | WraithBundle | external view | yes (view calls to module contracts) | none |
| `initialize` | WraithKernel | external | yes (`new WraithKernelHelper`) | one-time route init |
| `bindModules` | WraithKernel | external | no | `!modulesBound` only |
| `auditCall` | WraithKernel | external | yes (`helper.cacheNote`) | `learnerRouteOnly` + operator bind |
| `guardStatic` | WraithKernel | external | yes (`helper.probe`) | `learnerRouteOnly` + operator assert |
| `pulseDelegate` | WraithKernel | external | yes (`delegatecall`) | `learnerRouteOnly` + stage checks |
| `settleKernel` | WraithKernel | external | yes (cross-module view checks) | `learnerRouteOnly` + stage checks |
| `stateKey` | WraithKernel | public view | no | none |
| `cacheNote` | WraithKernelHelper | external | no | none |
| `probe` | WraithKernelHelper | external view | no | none |
| `commitFrame` | WraithKernelHelper | external | no | none |
| `initialize` | WraithSurvey | external | yes (`new WraithLiveTarget`) | one-time route init |
| `candidateAt` | WraithSurvey | external view | no | slot bounds check |
| `dispatchComplete` | WraithSurvey | public view | no | none |
| `survey` | WraithSurvey | external | yes (`target.call`) | `learnerRouteOnly` + operator bind |
| `sealSurvey` | WraithSurvey | external | yes (kernel view) | `learnerRouteOnly` + stage checks |
| `stageSilent` | WraithSurvey | external | no | `learnerRouteOnly` + staged checks |
| `commitSilent` | WraithSurvey | external | yes (`target.call`) | `learnerRouteOnly` + staged checks |
| `stagePrecompile` | WraithSurvey | external | no | `learnerRouteOnly` + staged checks |
| `commitPrecompile` | WraithSurvey | external | yes (`target.call`) | `learnerRouteOnly` + staged checks |
| `stageLive` | WraithSurvey | external | no | `learnerRouteOnly` + staged checks |
| `commitLive` | WraithSurvey | external | yes (`target.call`) | `learnerRouteOnly` + staged checks |
| `settle` | WraithLiveTarget | external pure | no | none |
| `initialize` | WraithContextLogic | external | no | one-time init |
| `stageContext` | WraithContextLogic | external | yes (kernel view) | `_requireRoute` + stage checks |
| `bindContext` | WraithContextLogic | external | yes (kernel view) | `_requireRoute` + stage checks |
| `armContext` | WraithContextLogic | external | yes (kernel/survey view) | `_requireRoute` + stage checks |
| `writeContext` | WraithContextLogic | external | yes (kernel/survey/logic view) | `_requireRoute` + staged sender/choice checks |
| `initialize` | WraithContextProxy | external | no | one-time init |
| `mirrorStage` | WraithContextProxy | external | yes (`delegatecall`) | origin + contract caller checks |
| `mirrorBind` | WraithContextProxy | external | yes (`delegatecall`) | origin + contract caller checks |
| `mirrorArm` | WraithContextProxy | external | yes (`delegatecall`) | origin + contract caller checks |
| `mirrorWrite` | WraithContextProxy | external | yes (`delegatecall`) | origin + contract caller checks |
| `initialize` | WraithGate | external | no | one-time route init |
| `openWindow` | WraithGate | external | yes (`address(this).call(finalizeWindow)`) | `learnerRouteOnly` + prerequisites |
| `bindCourier` | WraithGate | external | no | `learnerRouteOnly` + courier/memo checks |
| `stageCursor` | WraithGate | external | no | `learnerRouteOnly` + cursor/memo checks |
| `finalizeWindow` | WraithGate | external | no | `tx.origin==learner` + `msg.sender==courier` + `code.length==0` |
| `sealWindow` | WraithGate | external | no | `learnerRouteOnly` + final state checks |

## End-to-End Path Traces

### S-01: Actor -> Entity -> Asset (Kernel Entry)

1. `Challenge.register()`가 `challenger = tx.origin`을 기록하고 `registerLearner` + `initializeLearner`를 실행.
2. `initializeLearner`는 `_init`으로 learner별 컴포넌트를 배치.
3. learner-origin contract caller가 `WraithKernel.auditCall`로 stage를 시작하고 이후 체인을 완료.
4. 마지막에 `solve()`가 `_verify()`를 호출하여 `routeAnchor(learner) != 0`이면 `solvedByLearner[learner] = true` 설정.

Asset impact: 의도된 경로로 solved asset(`solvedByLearner`) 도달 가능.

Evidence: `source/Challenge.sol:9-19`, `source/BaseChallenge.sol:26-50`, `source/WraithSwitchyard.sol:46-65`, `source/WraithBundle.sol:43-59`

Conclusion: Reachable path confirmed (not a bug by itself).

### S-02: Actor Privilege Separation Violation (`bindModules`)

1. 공격자가 `WraithKernel.bindModules(...)` 직접 호출 시도 가능 (ACL 없음).
2. 함수는 `modulesBound`가 false일 때 1회 바인딩을 허용.
3. 정상 플로우에서 factory가 배포 중 즉시 `bindModules`를 호출하여 `modulesBound=true`를 선점.

Break point: 이후 호출은 `ModulesAlreadyBound()`로 revert.

Evidence: `source/WraithKernel.sol:44-51`, `source/WraithFactory.sol:45`

Conclusion: 정적 코드 스멜은 맞지만 일반 플로우에서는 race window가 매우 좁음. 동적 검증 필요.

### S-03: Forced Control Between Entities (`delegatecall` path)

1. `pulseDelegate(...)`가 `expectedStateKey`를 계산.
2. 고정 helper 주소로 `delegatecall(commitFrame)` 실행.
3. 직후 `stateKey() == expectedStateKey`를 강제 검증, 불일치 시 revert.

Break point: helper side-effect가 기대값과 다르면 즉시 차단.

Evidence: `source/WraithKernel.sol:99-107`, `source/WraithKernel.sol:200-205`

Conclusion: delegatecall 표면은 존재하나, 현재 코드에서는 helper가 고정되고 post-condition 체크가 강함.

### S-04: Control/Status Conflict (`finalizeWindow`)

1. `openWindow`가 내부 self-call로 `finalizeWindow(0,0)`를 시도하고 실패 시 `surveyFailed=true`를 설정.
2. `bindCourier`가 code 없는 예측 주소(`predictedCourier`)를 고정.
3. 실제 courier를 생성자에서 호출하면 생성 중 `msg.sender.code.length == 0` 조건을 만족하며 `finalizeWindow` 통과 가능.
4. 이후 `sealWindow`는 같은 courier에 대해 runtime code 존재와 `entrySize==0`을 동시에 요구.

Evidence: `source/WraithGate.sol:70-75`, `source/WraithGate.sol:77-99`, `source/WraithGate.sol:125-142`, `source/WraithGate.sol:167-171`

Conclusion: 상태 충돌을 이용하는 구조는 취약점이라기보다 퍼즐 의도 로직으로 보임.

### S-05: Trust Boundary Crossing (`tx.origin`)

1. BaseChallenge/Route/Context/Gate가 공통적으로 권한의 핵심 축을 `tx.origin`에 둠.
2. 따라서 learner가 트랜잭션을 시작하면 중간 공격 계약이 `msg.sender`가 되어도 route 조건을 통과 가능.
3. 다만 operator/stagedSender/memo 체인 조건이 있어 임의 오용은 추가 제약을 받음.

Evidence: `source/BaseChallenge.sol:21-43`, `source/WraithRoute.sol:18-22`, `source/WraithContext.sol:232-236`, `source/WraithGate.sol:126`

Conclusion: 명확한 trust-boundary risk. 실제 exploit성은 동적 단계에서 재검증 필요.

## Additional Scenario-Adjacent Findings

### A-01: Challenger Slot Griefing

- `Challenge.register()`는 첫 호출자만 `challenger`를 선점하고 이후 영구 잠금.
- 퍼블릭 환경에서 타 사용자가 먼저 호출하면 실제 풀이자 진행 차단 가능.
- Evidence: `source/Challenge.sol:9-12`
- Status: Unverified (운영 환경/인스턴스 모델 의존)

## Dead Ends

### D-01: Post-init `bindModules` takeover

- Reason: factory deployment 과정에서 `modulesBound`가 이미 true로 설정됨.
- Evidence: `source/WraithFactory.sol:45`, `source/WraithKernel.sol:45-46`

### D-02: Arbitrary helper swap for kernel delegatecall

- Reason: helper는 `initialize`에서 1회 생성 후 setter가 없음.
- Evidence: `source/WraithKernel.sol:37-42`

### D-03: EOA direct call to routed stage functions

- Reason: `msg.sender == tx.origin`이면 `learnerRouteOnly`에서 차단.
- Evidence: `source/WraithRoute.sol:20-22`

### D-04: Normal deployed contract calling `finalizeWindow`

- Reason: `finalizeWindow`는 `msg.sender.code.length == 0`을 요구하여 배포 완료 컨트랙트는 실패.
- Evidence: `source/WraithGate.sol:128-130`

### D-05: External `WraithFactory.deploy` output injection into challenge mappings

- Reason: 외부에서 만든 컴포넌트 주소를 `WraithSwitchyard`의 learner mapping에 주입할 write entrypoint 부재.
- Evidence: `source/WraithFactory.sol:26-48`, `source/WraithSwitchyard.sol:51-58`

## Vulnerability Checklist Snapshot (Present / Absent / Unclear)

- Access Control
- Present risk: `tx.origin` auth reliance, ACL 없는 `bindModules`.
- Evidence: `source/BaseChallenge.sol:21-43`, `source/WraithKernel.sol:44-51`

- Reentrancy
- No value-transfer reentrancy pattern identified; external calls mostly stage-validated.
- Evidence: `source/WraithSurvey.sol:227-238`, `source/WraithGate.sol:125-142`

- Delegatecall / Proxy
- Present: kernel helper delegatecall, proxy delegatecall.
- Constrained by fixed implementation and stage/memo checks.
- Evidence: `source/WraithKernel.sol:100-107`, `source/WraithContext.sol:293-301`

- Randomness / Ordering
- Seed-derived branch/slot selection and first-caller challenger lock are ordering sensitive.
- Evidence: `source/WraithSurvey.sol:57-67`, `source/Challenge.sol:9-12`

- Trust Assumptions
- Strongly present: call-chain origin trust + external call return-value assumptions.
- Evidence: `source/WraithRoute.sol:18-22`, `source/WraithSurvey.sol:89-107`

## Reachability of `isSolved()`

정적 관점에서 `isSolved()` 도달 경로는 명확하다.

`register()` -> `initializeLearner()`/`_init()` -> module stages satisfy bundle checks -> `solve()` -> `_verify()==true` -> `Challenge.isSolved()==true`

Evidence: `source/Challenge.sol:9-19`, `source/BaseChallenge.sol:26-50`, `source/WraithSwitchyard.sol:46-65`, `source/WraithBundle.sol:43-59`
