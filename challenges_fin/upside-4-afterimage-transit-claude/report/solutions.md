# upside-4-afterimage-transit — 풀이 보고서

---

## 섹션 1: 챌린지 요약

### 기본 정보

| 항목 | 내용 |
|------|------|
| 챌린지 이름 | upside-4-afterimage-transit |
| 난이도 | Hard |
| 한 줄 설명 | 두 개의 크로스 의존 상태 머신(Returndata 캡 검증 + EIP-1153 일시 저장소 검증)을 정해진 순서대로 완전히 통과해야 `isSolved()`를 true로 만드는 프로토콜 퍼즐 챌린지 |

---

### `isSolved()` 함수

```solidity
// Challenge.sol:17
function isSolved() external view returns (bool) {
    return challenger != address(0) && solvedByLearner[challenger];
}
```

이 함수가 `true`를 반환하려면 두 가지 조건이 동시에 만족되어야 합니다:

1. `challenger`가 `address(0)`이 아닐 것 — `register()`를 호출한 학습자(EOA)의 주소가 여기에 저장됩니다.
2. `solvedByLearner[challenger]`가 `true`일 것 — `BaseChallenge.solve()`가 성공적으로 실행되어 `_verify()`가 `true`를 반환해야만 이 플래그가 설정됩니다.

`_verify()`는 내부적으로 `AfterimageBundle.routeAnchor(learner)`를 호출하고, 이 함수가 `bytes32(0)`이 아닌 값을 반환해야만 통과합니다. `routeAnchor()`는 5개의 서브 앵커(entry, participant, returndata, transient, coupling)를 모두 통과해야 비로소 비-영 해시를 반환합니다.

---

### 컨트랙트 구조 테이블

| 파일명 | 역할 |
|--------|------|
| `Challenge.sol` | CTF 진입점. `register()` / `isSolved()` 제공. `AfterimageTransit`을 상속 |
| `IChallenge.sol` | 학습자 라이프사이클을 정의하는 인터페이스 |
| `BaseChallenge.sol` | 학습자 등록/초기화/풀이 라이프사이클 추상 구현. `tx.origin` 기반으로 동작 |
| `AfterimageTransit.sol` | 메인 챌린지. 팩토리를 통해 모듈을 배포하고, `_verify()`에서 번들로 검증을 위임 |
| `AfterimageFactory.sol` | 학습자별로 `wakeModule`, `shadeModule`, `Bundle`을 배포하고 연결 |
| `AfterimageReturndata.sol` | "wakeModule" — returndata 크기 캡 검증 5단계 상태 머신 |
| `AfterimageTransient.sol` | "shadeModule" — EIP-1153 일시 저장소 검증 6단계 상태 머신 |
| `AfterimageBundle.sol` | 두 모듈의 상태를 읽어 최종 `routeAnchor()` 검증 수행 |
| `AfterimageHarness.sol` | `tstore`/`tload` 래퍼. shadeModule이 일시 저장소 동작을 테스트할 때 사용 |
| `AfterimageOracle.sol` | 결정론적 블롭 데이터를 반환하는 바운디드/오버사이즈 두 종류의 오라클 |
| `AfterimageRoute.sol` | `learnerRouteOnly` 수정자 구현. `tx.origin == learner` + 컨트랙트 발신자 검증 |
| `AfterimageInterfaces.sol` | `IAfterimageReturndata` + `IAfterimageTransient` 인터페이스 정의 |

---

## 섹션 2: 근본 원인 (Root Cause)

### 비유로 이해하기

마법 상자에 조합 자물쇠가 달려 있다고 상상해 보세요. 자물쇠를 열려면 12개의 번호를 정해진 순서대로 입력해야 합니다. 각 번호는 이전 번호를 입력한 결과물로 만들어지고, 모든 번호는 공개된 재료(시드, 학습자 주소, 대리인 컨트랙트 주소)로 미리 계산할 수 있습니다. 자물쇠 자체에는 아무런 결함이 없지만, 열쇠를 만드는 방법을 알면 누구나 합법적으로 열 수 있습니다. 이것이 바로 이 챌린지의 핵심입니다.

### 취약점 분류

**Protocol Puzzle / Deterministic Commitment Scheme**

전통적인 취약점(재진입, 접근 제어 우회, 가격 오라클 조작 등)은 존재하지 않습니다. 대신 이 챌린지의 "취약점"은 **모든 검증 값(memo, ticket, receipt)이 공개 입력값만으로 완전히 결정론적으로 계산 가능하다**는 설계 특성입니다.

### 핵심 코드 발췌

**`BaseChallenge.sol:66` — seed 생성 (완전 예측 가능)**
```solidity
// BaseChallenge.sol:66
function _generate(address learner) internal view returns (bytes32) {
    return keccak256(abi.encodePacked(block.chainid, address(this), learner, problemName()));
}
```

**`AfterimageRoute.sol:22-26` — `learnerRouteOnly` 수정자**
```solidity
// AfterimageRoute.sol:22-26
modifier learnerRouteOnly() {
    if (tx.origin != learner) revert LearnerOriginOnly(learner, tx.origin);
    if (msg.sender == tx.origin || msg.sender.code.length == 0) revert Accessgrant();
    _;
}
```

**`AfterimageReturndata.sol:231-238` — 오퍼레이터 바인딩 (usher 첫 호출자 고정)**
```solidity
// AfterimageReturndata.sol:231-238
function _bindOperator() internal {
    if (usher == address(0)) {
        usher = msg.sender;
        ribbonRoute = keccak256(abi.encodePacked(seed, learner, msg.sender, "AFTER_ROUTE"));
        return;
    }
    if (usher != msg.sender) revert OperatorMismatch(usher, msg.sender);
}
```

### 각 줄이 왜 문제가 되는가

1. **`_generate()` — seed가 완전히 예측 가능**: `block.chainid`, `address(this)`, `learner`(EOA 주소), `problemName()`은 모두 트랜잭션을 보내기 전에 알 수 있는 공개 정보입니다. 따라서 등록 전에 seed를 미리 계산할 수 있습니다.

2. **`learnerRouteOnly` — 대리인 컨트랙트(usher) 필수**: `tx.origin == learner`이면서 동시에 `msg.sender`가 코드를 가진 컨트랙트여야 합니다. 공격자는 반드시 별도의 헬퍼 컨트랙트(usher)를 배포해야 하는데, 이 컨트랙트의 주소도 `CREATE` opcode의 결정론적 특성(배포자 주소 + nonce)으로 미리 알 수 있습니다.

3. **`_bindOperator()` — 첫 번째 호출자가 usher로 고정**: `usher == address(0)`일 때 처음 호출한 컨트랙트 주소가 영구적으로 usher로 설정됩니다. 공격자가 의도적으로 자신의 컨트랙트를 먼저 호출하면 usher를 획득합니다. seed + learner + usher 주소가 확정되면 이후의 **모든** memo/ticket/receipt 값을 오프체인에서 미리 계산할 수 있습니다.

---

## 섹션 3: 위협 모델 / 위협 시나리오

### 6축 분류 테이블

| 축 | 분류 | 설명 | 코드 증거 |
|----|------|------|-----------|
| **Actor** | 공격자 EOA | 챌린지에 등록된 학습자. `register()` 호출로 `challenger`로 설정됨 | `Challenge.sol:11` — `challenger = tx.origin` |
| **Actor** | Usher 컨트랙트 | 공격자가 배포한 헬퍼 컨트랙트. `learnerRouteOnly`를 통과하기 위해 `msg.sender`로 기능 | `AfterimageRoute.sol:25` — `msg.sender.code.length > 0` |
| **Entity** | `AfterimageReturndata` (wakeModule) | returndata 캡 프로토콜 상태 머신. 모든 상태 변경 함수가 `learnerRouteOnly`로 보호 | `AfterimageReturndata.sol:70,85,109,136,152` |
| **Entity** | `AfterimageTransient` (shadeModule) | EIP-1153 일시 저장소 검증 상태 머신. 동일한 `learnerRouteOnly` 보호 | `AfterimageTransient.sol:46,61,82,108,136,156` |
| **Asset** | `solvedByLearner[challenger]` | 이 플래그가 `true`로 설정되면 `isSolved()`가 `true`를 반환하여 CTF 클리어 | `BaseChallenge.sol:45-47` |
| **Asset** | 각 모듈의 `usher` 슬롯 | 첫 번째 호출자로 고정. 두 모듈의 usher가 동일해야 `_participantAnchor()`를 통과 | `AfterimageBundle.sol:54` |
| **Flow** | `register()` → 모듈 배포 → usher 호출 11회 → `solve()` | 완전한 공격 흐름. seed 예측성 덕분에 모든 값을 오프체인 계산 가능 | `Challenge.sol:9-15`, `AfterimageFactory.sol:18-36` |
| **Status** | `usher == address(0)` (초기 상태) | 첫 호출 전에만 usher가 바인딩 가능. 공격자가 먼저 호출하면 usher 획득 | `AfterimageReturndata.sol:231-233` |
| **Control** | `learnerRouteOnly` | `tx.origin == learner` AND `msg.sender.code.length > 0` AND `msg.sender != tx.origin` | `AfterimageRoute.sol:22-26` |
| **Control** | Ticket/Memo/Receipt 검증 체인 | 모든 값은 결정론적 keccak256 계산. seed와 usher 주소를 알면 오프체인에서 전부 계산 가능 | `AfterimageReturndata.sol:74-82`, `AfterimageTransient.sol:50-58` |

---

### 위협 시나리오 문장

> **[Ticket/Memo/Receipt 검증 값이 모두 공개 입력(seed, learner, usher)으로부터 결정론적으로 계산 가능한 점]** 때문에,
> **[공격자 EOA]**가 **[Challenge.register() → Usher.execute() → Challenge.solve()]**를 통해
> **[AfterimageReturndata 및 AfterimageTransient 상태 머신]**에 작용하여
> **[solvedByLearner[challenger] 플래그]**에 영향을 줄 수 있다.

---

### 매칭 코어 패턴

**Pattern 01: Actor → Entity → Asset**

공격자(Actor)가 두 개의 모듈 컨트랙트(Entity)를 정해진 순서대로 완전히 통과함으로써 `solvedByLearner` 플래그(Asset)를 `true`로 설정합니다.

---

### 단계별 공격 흐름

```
Step 0: 공격자 EOA가 Challenge.register() 호출
  → Result: challenger = EOA, seed 생성, wakeModule/shadeModule/bundle 배포

Step 0b: usher 컨트랙트 배포 (CREATE로 주소 사전 예측 가능)
  → Result: seed + learner + usher 주소 확정 → 모든 commitment 값 오프체인 계산 가능

Step 1: Usher → AfterimageTransient.tieRibbon(binder, ticket)
  → Result: Transient.usher = Usher 주소, ribbonKnot 초기화, nonce = 1

Step 2: Usher → AfterimageReturndata.liftVeil(memo, ticket)
  → Result: Returndata.usher = Usher 주소 (동일), veilGlyph 설정

Step 3: Usher → AfterimageTransient.pressGlass(receipt)
  → Result: TSTORE sticky 테스트 통과, sawVelvet = true, successMask |= 0x01

Step 4: Usher → AfterimageReturndata.tasteWake(128, receipt)
  → Result: 오버사이즈 오라클(4096 bytes > cap 1024) 리버트로 sawCapRevert = true, surveyCommit 설정

Step 5: Usher → AfterimageTransient.echoGlass(memo, ticket)
  → Result: TSTORE 롤백 테스트 통과, heardEcho = true, successMask |= 0x02

Step 6: Usher → AfterimageTransient.pinLantern(memo, ticket)
  → Result: TSTORE 클린업 테스트 통과, lanternPinned = true, successMask |= 0x04

Step 7: Usher → AfterimageReturndata.windSpool(words, memo, ticket)
  → Result: captureWindow 계산(fp % 7 + 2), spoolGlyph 설정

Step 8: Usher → AfterimageReturndata.sipSpool(receipt)
  → Result: 바운디드 오라클에서 블롭 복사, stagedCopyHash 저장

Step 9: Usher → AfterimageTransient.snuffLantern(receipt)
  → Result: TSTORE settle 테스트 통과, lanternSnuffed = true, successMask |= 0x08 (= 0x0F)

Step 10: Usher → AfterimageReturndata.lacquerSpool(receipt)
  → Result: copiedReturndataHash == spoolHash 검증 통과, lacquerMark 설정

Step 11: Usher → AfterimageTransient.nameNight(receipt)
  → Result: successMask == 0x0F, nonce = 6, nightMark 설정. 두 상태 머신 완전 완료

Step 12: 공격자 EOA가 Challenge.solve() 호출
  → Result: routeAnchor() 5개 서브앵커 전부 통과 → solvedByLearner[EOA] = true

isSolved() = true
```

---

## 섹션 4: 풀이 (익스플로잇)

### 전략 선택 근거

FP/TP 트리아지 결과, 유일한 TP는 **S-01 (프로토콜 완전 실행)**이었습니다. 나머지 8개 시나리오(S-02~S-07, Q-01, Q-02)는 모두 FP로 폐기되었습니다:

- **S-02 (usher 슬롯 하이재킹)**: `learnerRouteOnly`의 `tx.origin == learner` 조건이 외부 레이싱을 차단
- **S-03 (하네스 강제 상태)**: EIP-1153 트랜잭션 간 초기화로 크로스-트랜잭션 간섭 불가
- **S-04 (오라클 블롭 조작)**: `boundLab[msg.sender]` 게이트가 외부 호출 차단
- **S-05/S-06 (재초기화/링크 프론트런)**: 팩토리 배포가 단일 트랜잭션 내에서 원자적으로 실행됨
- **S-07 (다른 usher 사용)**: `_participantAnchor()`의 usher 동일성 검증이 분리 사용을 차단

S-01은 **복잡한 취약점 없이 프로토콜을 올바르게 실행하는 것 자체**가 풀이 방법입니다. seed의 완전한 예측 가능성 덕분에 usher 컨트랙트 내부에서 모든 commitment 값을 온체인에서 직접 계산할 수 있어, 별도의 오프체인 사전 계산 없이 단일 `execute()` 트랜잭션으로 11단계를 완료할 수 있습니다.

---

### 공격 전제 조건 체크리스트

- [x] 챌린지 컨트랙트 주소와 체인 ID 파악 (seed 계산에 필요)
- [x] 공격자 EOA 주소 확보 (`learner` = `tx.origin`)
- [x] `Challenge.register()`가 아직 호출되지 않은 상태 (`challenger == address(0)`)
- [x] usher 컨트랙트 배포 전 주소 예측 (nonce = 0으로 `CREATE` 주소 결정론적)
- [x] 두 모듈에서 동일한 usher 컨트랙트를 **첫 번째 호출자**로 등록

---

### 익스플로잇 컨트랙트 (Solve.s.sol)

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

// ExecState 구조체: 11단계 프로토콜 실행에 필요한 모든 상태를 메모리에 저장
struct ExecState {
    bytes32 seed;        // 학습자별 시드 (모든 commitment의 근원)
    address learner;     // tx.origin (등록된 EOA)
    address usherAddr;   // address(this) (이 컨트랙트가 usher)
    address wakeAddr;    // AfterimageReturndata 주소
    address shadeAddr;   // AfterimageTransient 주소
    bytes32 T_ribbonRoute; // Transient 모듈의 ribbonRoute
    bytes32 R_ribbonRoute; // Returndata 모듈의 ribbonRoute
    bytes32 ribbonKnot;  // 단계마다 업데이트되는 누적 해시 (롤링 앵커)
    bytes32 veilGlyph;   // liftVeil 후 Returndata에 저장된 글리프
    bytes32 fp;          // 오버사이즈 오라클 핑거프린트 (captureWindow 계산에 사용)
    bytes32 surveyCommit; // tasteWake 후 저장된 커밋
    bytes32 lanternMark; // pinLantern 후 저장된 마크
    bytes32 spoolGlyph;  // windSpool/sipSpool/lacquerSpool 에 걸쳐 갱신되는 글리프
    bytes32 stagedCopyHash; // sipSpool 후 저장된 복사 해시
    uint256 stagedCopySize; // sipSpool 후 저장된 복사 크기
    uint256 captureWindow;  // 바운디드 오라클 단어 수 = (fp % 7) + 2
    uint256 cap;            // returndata 캡 = 1024 bytes
}

contract Usher {
    IAfterimageReturndata public immutable wake;
    IAfterimageTransient public immutable shade;

    constructor(address wake_, address shade_) {
        wake = IAfterimageReturndata(wake_);
        shade = IAfterimageTransient(shade_);
    }

    function execute() external {
        ExecState memory s;
        // seed를 shadeModule에서 읽어옴 (wakeModule에서도 동일)
        s.seed = shade.seed();
        s.learner = tx.origin;  // 반드시 등록된 EOA여야 함
        s.usherAddr = address(this);  // 이 컨트랙트가 두 모듈의 usher
        s.wakeAddr = address(wake);
        s.shadeAddr = address(shade);

        // 두 모듈 각각의 ribbonRoute 사전 계산
        // 이 값이 모든 ticket/memo/receipt의 기반이 됨
        s.T_ribbonRoute = keccak256(abi.encodePacked(
            s.seed, s.learner, s.usherAddr, "TRANSIENT_ROUTE"
        ));
        s.R_ribbonRoute = keccak256(abi.encodePacked(
            s.seed, s.learner, s.usherAddr, "AFTER_ROUTE"
        ));

        // 11단계 순서대로 실행 (Step 1~11)
        _step1(s);   // tieRibbon: Transient usher 바인딩
        _step2(s);   // liftVeil: Returndata usher 바인딩 (동일 usher 필수)
        _step3(s);   // pressGlass: TSTORE sticky 테스트
        _step4(s);   // tasteWake: 오버사이즈 프로브 (cap 초과 리버트 확인)
        _step5(s);   // echoGlass: TSTORE 롤백 테스트
        _step6(s);   // pinLantern: TSTORE 클린업 테스트
        _step7(s);   // windSpool: 바운디드 캡처 준비
        _step8(s);   // sipSpool: 바운디드 오라클 블롭 복사
        _step9(s);   // snuffLantern: TSTORE settle 테스트
        _step10(s);  // lacquerSpool: 복사 해시 검증 최종화
        _step11(s);  // nameNight: 전체 라이프사이클 봉인
    }

    // Step 1: tieRibbon — Transient 모듈에 usher를 처음으로 바인딩
    // binder와 ticket은 T_ribbonRoute + seed + usherAddr로 결정론적 계산
    function _step1(ExecState memory s) internal {
        bytes32 binder = keccak256(abi.encodePacked(
            s.T_ribbonRoute, s.seed, s.usherAddr, "TRANSIENT_BIND"
        ));
        bytes32 ticket = keccak256(abi.encodePacked(
            s.seed, s.learner, s.usherAddr, s.T_ribbonRoute,
            binder, uint256(1), "TRANSIENT_BIND"
        ));
        shade.tieRibbon(binder, ticket);
        // ribbonKnot은 이후 모든 단계의 롤링 해시로 사용됨
        s.ribbonKnot = keccak256(abi.encodePacked(
            s.T_ribbonRoute, binder, ticket, uint256(1), s.shadeAddr
        ));
    }

    // Step 2: liftVeil — Returndata 모듈에 동일 usher 바인딩
    // _participantAnchor()가 두 모듈의 usher가 동일한지 검증하므로 반드시 같은 컨트랙트가 호출해야 함
    function _step2(ExecState memory s) internal {
        bytes32 memo = keccak256(abi.encodePacked(
            s.R_ribbonRoute, s.seed, s.usherAddr, "AFTER_SURVEY_OPEN"
        ));
        bytes32 ticket = keccak256(abi.encodePacked(
            s.seed, s.learner, s.usherAddr, s.R_ribbonRoute,
            memo, uint256(1), "AFTER_SURVEY_OPEN"
        ));
        wake.liftVeil(memo, ticket);
        // veilGlyph는 Step 3 (pressGlass) receipt 계산에 필요
        s.veilGlyph = keccak256(abi.encodePacked(
            s.R_ribbonRoute, memo, ticket, s.usherAddr, s.wakeAddr
        ));
    }

    // Step 3: pressGlass — TSTORE가 트랜잭션 내에서 영속하는지 테스트 (EIP-1153 sticky 검증)
    // receipt는 ribbonKnot과 이미 설정된 veilGlyph를 포함
    function _step3(ExecState memory s) internal {
        bytes32 receipt = keccak256(abi.encodePacked(
            s.ribbonKnot, s.veilGlyph, s.usherAddr, s.shadeAddr, "HOLD_DRAFT"
        ));
        shade.pressGlass(receipt);
        // glassMark와 함께 ribbonKnot을 롤링 업데이트
        bytes32 glassMark = keccak256(abi.encodePacked(
            s.ribbonKnot, receipt, uint256(2), uint8(0x01)
        ));
        s.ribbonKnot = keccak256(abi.encodePacked(s.ribbonKnot, glassMark));
    }

    // Step 4: tasteWake — 오버사이즈 오라클(128 words = 4096 bytes)이 cap(1024)를 초과해
    // assembly 리버트를 발생시키는지 확인. sawCapRevert = true가 목표
    function _step4(ExecState memory s) internal {
        uint256 oversizeWords = 128; // 128 × 32 = 4096 bytes > cap 1024
        bytes32 receipt = keccak256(abi.encodePacked(
            s.veilGlyph, oversizeWords, s.usherAddr, s.wakeAddr, "AFTER_OVERSIZE"
        ));
        wake.tasteWake(oversizeWords, receipt);
        // fp를 읽어서 captureWindow 계산: (fp % 7) + 2 → 2~8 단어
        s.fp = wake.wakeFingerprint();
        s.cap = wake.cap(); // = 1024
        s.surveyCommit = keccak256(abi.encodePacked(
            s.R_ribbonRoute, s.fp, receipt, s.usherAddr,
            uint256(1), true, s.cap
        ));
        s.captureWindow = (uint256(s.fp) % 7) + 2;
    }

    // Step 5: echoGlass — TSTORE가 리버트된 서브콜에서 롤백되는지 테스트 (EIP-1153 rollback 검증)
    // openThenAbort()가 TSTORE 후 revert → TLOAD는 0을 반환해야 함
    function _step5(ExecState memory s) internal {
        bytes32 memo = keccak256(abi.encodePacked(
            s.ribbonKnot, s.surveyCommit, uint8(0x01), "ROLLBACK_PROOF"
        ));
        bytes32 ticket = keccak256(abi.encodePacked(
            s.seed, s.learner, s.usherAddr, s.T_ribbonRoute,
            memo, s.ribbonKnot, uint8(0x01), uint256(3), "ROLLBACK_PROOF"
        ));
        shade.echoGlass(memo, ticket);
        bytes32 echoMark = keccak256(abi.encodePacked(
            s.ribbonKnot, memo, ticket, uint256(3), uint8(0x03)
        ));
        s.ribbonKnot = keccak256(abi.encodePacked(s.ribbonKnot, echoMark));
    }

    // Step 6: pinLantern — TSTORE 쓰기 + 지우기가 정상 동작하는지 테스트 (EIP-1153 cleanup 검증)
    // fp(wakeFingerprint)를 memo 계산에 포함
    function _step6(ExecState memory s) internal {
        bytes32 memo = keccak256(abi.encodePacked(
            s.ribbonKnot, s.fp, uint8(0x03), "ARM_CLEANUP"
        ));
        bytes32 ticket = keccak256(abi.encodePacked(
            s.seed, s.learner, s.usherAddr, s.T_ribbonRoute,
            memo, s.ribbonKnot, uint8(0x03), uint256(4), "ARM_CLEANUP"
        ));
        shade.pinLantern(memo, ticket);
        s.lanternMark = keccak256(abi.encodePacked(
            s.ribbonKnot, memo, ticket, uint256(4), uint8(0x07)
        ));
        s.ribbonKnot = keccak256(abi.encodePacked(s.ribbonKnot, s.lanternMark));
    }

    // Step 7: windSpool — 바운디드 캡처 준비. captureWindow 단어 수로 오라클을 호출할 계획 설정
    function _step7(ExecState memory s) internal {
        bytes32 memo = keccak256(abi.encodePacked(
            s.surveyCommit, s.fp, s.ribbonKnot, s.cap, s.captureWindow, "AFTER_ARM"
        ));
        bytes32 ticket = keccak256(abi.encodePacked(
            s.seed, s.learner, s.usherAddr, s.surveyCommit,
            s.captureWindow, memo, uint8(0x07), uint256(1), "AFTER_ARM"
        ));
        wake.windSpool(s.captureWindow, memo, ticket);
        s.spoolGlyph = keccak256(abi.encodePacked(
            s.surveyCommit, memo, ticket, s.captureWindow, s.usherAddr, s.ribbonKnot
        ));
    }

    // Step 8: sipSpool — 바운디드 오라클에서 실제로 블롭을 복사
    // _boundedCopy()가 captureWindow 단어의 데이터를 returndatacopy로 읽고 해시 저장
    function _step8(ExecState memory s) internal {
        bytes32 receipt = keccak256(abi.encodePacked(
            s.spoolGlyph, s.captureWindow, s.usherAddr, s.wakeAddr, "AFTER_EXEC"
        ));
        wake.sipSpool(receipt);
        s.stagedCopyHash = wake.stagedCopyHash();
        s.stagedCopySize = wake.stagedCopySize();
        s.spoolGlyph = keccak256(abi.encodePacked(
            s.spoolGlyph, s.stagedCopyHash, s.stagedCopySize, receipt
        ));
    }

    // Step 9: snuffLantern — TSTORE settle 테스트 (쓰고 즉시 0으로 지우면 TLOAD는 0 반환)
    function _step9(ExecState memory s) internal {
        bytes32 receipt = keccak256(abi.encodePacked(
            s.ribbonKnot, s.spoolGlyph, uint8(0x07),
            s.usherAddr, s.shadeAddr, "EXECUTE_CLEANUP"
        ));
        shade.snuffLantern(receipt);
        s.ribbonKnot = keccak256(abi.encodePacked(
            s.ribbonKnot, receipt, uint256(5), uint8(0x0F)
        ));
    }

    // Step 10: lacquerSpool — copiedReturndataHash == spoolHash 검증
    // 바운디드 오라클과 초기화 시의 _buildBlob()이 동일한 결과를 산출하므로 항상 일치
    function _step10(ExecState memory s) internal {
        bytes32 receipt = keccak256(abi.encodePacked(
            s.spoolGlyph, s.stagedCopyHash, s.stagedCopySize,
            s.lanternMark, s.usherAddr, s.wakeAddr, "AFTER_SEAL"
        ));
        wake.lacquerSpool(receipt);
        s.spoolGlyph = wake.spoolGlyph(); // lacquerSpool 후 갱신된 값 읽기
    }

    // Step 11: nameNight — 최종 봉인. successMask == 0x0F, nonce = 6 조건 충족 후 nightMark 설정
    function _step11(ExecState memory s) internal {
        bytes32 lacquerMark = wake.lacquerMark();
        bytes32 receipt = keccak256(abi.encodePacked(
            s.ribbonKnot, lacquerMark, s.T_ribbonRoute, uint256(6), "SEAL_LIFECYCLE"
        ));
        shade.nameNight(receipt);
    }
}
```

---

### `forge test` 결과

```
[PASS] testExploit() (gas: 7,388,398)

Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 12.5ms

Ran 1 test suite in 12.5ms (12.5ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

---

### 온체인 트랜잭션 해시 및 브로드캐스트 로그 요약

**트랜잭션 해시 목록** (`evidence/tx/tx-hash.txt`):

| # | 트랜잭션 해시 |
|---|---------------|
| 1 | `0x454727732b1fa4e97919fc4afcbcbf89054801f97cd0c7fed72d9e5e84af2407` |
| 2 | `0x406a0e6d08bfee6a4e6c5c5196900905828d14393c566cd28b024b48b770d8b8` |
| 3 | `0x979d6b1688081cad798c6452c3af6de22c04491056530af101334c3d813bc419` |
| 4 | `0x198fea59530cba22209631ef451aad59b818f68ce47c96f93b0af41e3f5f6f9f` |

**브로드캐스트 로그 핵심 요약** (`evidence/tx/broadcast-output.txt`):

```
=== Pre-attack state ===
learner: 0x08B5e2bc8E5CC8b1272475d628f2BBC40E591B6F
isSolved: false

Calling register()...
  → seed: 0x9feee1486424bce2f3a13191c5aaafce0c81ee1ae14d0204bfb9069dea217c45
  → wakeModule:  0xfB84E79B9D72CEb0626D26cD05eaa0Dc9Ac1F35F
  → shadeModule: 0x9645715C1DD39b4BC12D6c6BDb4631EDa83Af729
  → bundle:      0xC45d9ed93A5085aC1230B3C10fb170cbD24f9beF

Deploying Usher...
  → Usher deployed at: 0xc52149D7fc654DA57E9b51323EBcEf4F2460d3cA

Executing protocol...
  [tasteWake] 오버사이즈 오라클 4096 bytes → cap 1024 초과 → [Revert] EvmError: Revert ✓ (의도된 동작)
  [echoGlass] openThenAbort() → LOCKED_REVERT → draftOpen() = 0 ✓
  [windSpool] captureWindow = 4 (fp % 7 + 2)
  [sipSpool]  stagedCopyHash: 0x537ddf..., stagedCopySize: 192
  [lacquerSpool] successMask = 0x0F ✓, lacquerMark 설정
  [nameNight] nonce = 6, copiedReturndataHash = 0x537ddf... ✓

Calling solve()...
  → routeAnchor(): nonce=6 ✓, successMask=0x0F ✓, fingerprint 일치 ✓, hash 일치 ✓
  → solvedByLearner[EOA] = true

=== Post-attack state ===
isSolved: true
SUCCESS: challenge solved

ONCHAIN EXECUTION COMPLETE & SUCCESSFUL.
```

---

## 섹션 5: 플래그

```
UPSIDE{cf41ff3e8be46cc924ab82aeb44ad2d8acd4ff90c11aadc3d5575b8bb3a47a7e}
```

---

## 섹션 6: 사고 과정

### 소스 코드 첫 독해

가장 먼저 `Challenge.sol`과 `BaseChallenge.sol`을 읽었습니다. `isSolved()`가 `solvedByLearner[challenger]` 하나만 체크한다는 것을 확인한 후, 이 플래그를 설정하는 `BaseChallenge.solve()`로 따라갔습니다. `_verify()`가 `AfterimageBundle.routeAnchor()`를 호출한다는 것을 알게 되었고, 자연스럽게 `AfterimageBundle.sol`을 다음으로 열었습니다.

### 첫 번째 의심 지점

`routeAnchor()`가 5개의 서브앵커를 모두 통과해야 한다는 것을 보고 상당히 복잡한 프로토콜임을 직감했습니다. 특히 `_transientAnchor()`에서 `nonce >= 6`, `successMask == 0x0F` 같은 조건을 보며 "이건 단순한 취약점 챌린지가 아니라 프로토콜을 올바르게 구현해야 하는 퍼즐이다"라는 가설이 생겼습니다.

### 세운 가설과 폐기된 가설들

**가설 H1 — `initialize()` 프론트런 (S-05)**: `AfterimageReturndata.initialize()`에 caller 접근 제어가 없다는 것을 발견했을 때 "배포 직후에 먼저 `initialize()`를 호출하면 어떨까?" 하고 생각했습니다. 하지만 `AfterimageFactory.deploy()`를 자세히 읽으니 컨트랙트 생성과 `initialize()` 호출이 동일 트랜잭션 내에서 연속으로 일어납니다. EVM에서 단일 트랜잭션 내 명령어 사이에는 어떤 외부 트랜잭션도 끼어들 수 없으므로, 이 경로는 즉시 FP로 판정했습니다.

**가설 H2 — 하네스 TSTORE 간섭 (S-03)**: `AfterimageHarness`의 `openDraft()`, `clearDraft()`에 접근 제어가 없다는 것을 보고 "다른 트랜잭션에서 먼저 TSTORE를 설정하면 `pressGlass()`가 오동작하지 않을까?" 하고 생각했습니다. 하지만 EIP-1153의 핵심 특성인 "트랜잭션 시작 시 모든 TSTORE 슬롯이 0으로 초기화된다"는 규칙이 이를 완전히 차단합니다. FP로 폐기.

**가설 H3 — 오라클 블롭 조작 (S-04)**: `copiedReturndataHash == spoolHash` 검증을 속이는 방법을 찾다가 오라클을 직접 호출하는 것을 생각했습니다. 하지만 `boundLab[msg.sender]` 게이트가 팩토리만 `bindLab()`을 호출할 수 있도록 제한하므로, 외부 공격자가 오라클을 직접 호출하는 것은 불가능합니다. FP로 폐기.

### 진짜 해법을 확인한 증거

`BaseChallenge.sol:66`의 seed 계산 코드를 다시 보았을 때가 터닝포인트였습니다:

```solidity
keccak256(abi.encodePacked(block.chainid, address(this), learner, problemName()));
```

모든 입력이 공개 정보입니다. 그 순간 "seed가 예측 가능하고, usher 주소도 `CREATE`의 결정론적 특성으로 사전에 알 수 있으므로, 모든 commitment 값을 미리 계산할 수 있다"는 것을 깨달았습니다. 이후 각 단계의 ticket/memo/receipt 계산 로직을 하나씩 추적하여 모두 결정론적으로 계산 가능함을 확인했습니다.

### 익스플로잇 개발 중 장애물

**장애물 1 — 인터리빙된 실행 순서**: 두 모듈(wakeModule, shadeModule)이 서로 상대방의 상태를 읽는다는 크로스-의존성을 처음에 완전히 파악하지 못했습니다. `pressGlass()`가 `wakeModule.veilGlyph()`를 읽고, `echoGlass()`가 `wakeModule.surveyCommit()`을 읽는 등의 의존성 그래프를 전부 매핑한 후에야 올바른 11단계 순서를 확정할 수 있었습니다.

**장애물 2 — ribbonKnot의 롤링 업데이트**: `ribbonKnot`이 각 Transient 단계마다 갱신된다는 것을 처음에 놓쳤습니다. 컨트랙트 내부에서 `ribbonKnot`을 업데이트하지만, usher 컨트랙트의 `ExecState` 메모리에서는 이를 수동으로 추적해야 합니다. 각 단계 이후의 `ribbonKnot` 값을 단계별로 재계산하는 로직을 추가하여 해결했습니다.

**장애물 3 — `spoolGlyph` 갱신 타이밍**: `snuffLantern()`이 `wakeModule.spoolGlyph()`의 **sipSpool 이후 갱신된 값**을 사용한다는 것을 주의해야 했습니다. `sipSpool()` 실행 후 `stagedCopyHash`와 함께 `spoolGlyph`가 다시 계산되므로, receipt 계산에는 새로운 `spoolGlyph`를 사용해야 합니다.

**장애물 4 — `lacquerSpool()`의 successMask 의존성**: `lacquerSpool()` 내부에서 `transient_.successMask()`를 읽어 lacquerMark를 계산합니다. 이 시점에는 `snuffLantern()`이 이미 실행되어 `successMask == 0x0F`이어야 합니다. 따라서 Step 9(snuffLantern)가 반드시 Step 10(lacquerSpool) 이전에 완료되어야 한다는 순서를 확인했습니다.

---

## 섹션 7: AI 기여 분류

| Phase | 사용 스킬 | AI의 구체적 기여 | 사람이 직접 결정한 것 |
|-------|-----------|-----------------|----------------------|
| Phase 1 (탐색) | Initial Observations 작성 | 12개 소스 파일의 역할, 모듈 간 관계, `isSolved()` 도달 경로, `learnerRouteOnly` 의미를 체계적으로 정리 | 어떤 파일을 먼저 읽을지 순서 결정; "전통적인 취약점이 없는 프로토콜 퍼즐"이라는 큰 그림 판단 |
| Phase 2 (정적 분석) | Static Findings + Threat Model 작성 | 7개 후보 취약점의 공격 경로 추적, 6축 분류 테이블 구성, 크로스-모듈 의존성 그래프 작성 | 각 경로가 실제로 가능한지/불가능한지에 대한 EVM 규칙 및 컨텍스트 적용 판단 |
| Phase 3 (트리아지) | FP/TP Triage 작성 | 9개 시나리오를 체계적으로 검토하여 S-01 하나만 TP로 확정, 나머지 8개의 차단 근거 명시 | "프로토콜 실행 자체가 풀이"라는 해석; 쇼트컷 경로가 없음을 최종 판단 |
| Phase 4 (익스플로잇) | Usher 컨트랙트 코드 작성 + 테스트 | 11단계 인터리빙 실행 순서 정확히 구현, 각 단계의 commitment 계산 로직 작성, forge test 및 온체인 브로드캐스트 실행 | 단계별 ExecState 추적 방식 선택; ribbonKnot 롤링 업데이트를 메모리에서 수동 추적하는 설계 결정 |
