# Initial Observations: upside-4-afterimage-transit

## Scope and Method

- 기준 문서: `AGENTS.md`, `skills/threat-modeling/SKILL.md`
- 분석 대상: `challenges/upside-4-afterimage-transit/source/*.sol` (읽기 전용)
- 분석 순서: `Challenge/IChallenge/BaseChallenge` → `AfterimageTransit` → interfaces → harness/setup → supporting contracts

## File/Contract Map

- `Challenge.sol`: 챌린지 엔트리포인트(`register`, `isSolved`) (source/Challenge.sol:9-19)
- `BaseChallenge.sol`: learner 등록/초기화/검증 공통 로직 (source/BaseChallenge.sol:21-70)
- `AfterimageTransit.sol`: 모듈 배포/검증 어댑터(`_init`, `_verify`) (source/AfterimageTransit.sol:34-51)
- `AfterimageFactory.sol`: wake/shade/bundle 배포 및 오라클 바인딩 (source/AfterimageFactory.sol:18-36)
- `AfterimageBundle.sol`: 최종 routeAnchor 검증기 (source/AfterimageBundle.sol:21-129)
- `AfterimageReturndata.sol`: wake 모듈 상태머신 + returndata copy/size 증명 (source/AfterimageReturndata.sol:70-238)
- `AfterimageTransient.sol`: shade 모듈 상태머신 + transient storage 관찰 증명 (source/AfterimageTransient.sol:46-184)
- `AfterimageHarness.sol`: `tstore/tload` 실험 하네스 (source/AfterimageHarness.sol:12-45)
- `AfterimageOracle.sol`: bounded/oversize 오라클 (source/AfterimageOracle.sol:15-60)
- `AfterimageRoute.sol`: `learnerRouteOnly` 접근 제어 베이스 (source/AfterimageRoute.sol:11-26)

## Success Condition

- 최종 성공식: `challenger != 0 && solvedByLearner[challenger]` (source/Challenge.sol:17-19)
- `challenger`는 최초 `register()` 호출 시 `tx.origin`으로 1회 설정 (source/Challenge.sol:10-12)
- `solvedByLearner[learner]`는 `solve()`에서 `_verify(...) == true`일 때만 설정 (source/BaseChallenge.sol:40-47)
- `_verify` 핵심: `AfterimageBundle(bundle).routeAnchor(learner) != 0` (source/AfterimageTransit.sol:41-46)

## Key Controls and Constraints

- 전역 learner 식별이 `tx.origin` 기반 (`registerLearner`, `initializeLearner`, `solve`) (source/BaseChallenge.sol:21-43)
- 모듈 핵심 함수는 `learnerRouteOnly` 적용:
  - `tx.origin == learner`
  - `msg.sender != tx.origin`
  - `msg.sender.code.length > 0`
  (source/AfterimageRoute.sol:22-26)
- 결과적으로 EOA 직접호출은 차단되고, learner EOA가 트리거한 중간 컨트랙트(usher) 호출만 허용됨.
- 두 모듈은 최초 호출자 컨트랙트를 `usher`로 고정하며 이후 불일치 시 revert (source/AfterimageReturndata.sol:231-238, source/AfterimageTransient.sol:176-183)

## Verification Surface (What Must Become True)

`routeAnchor`가 0이 아니려면 다음 축이 모두 충족되어야 함 (source/AfterimageBundle.sol:21-129):

1. Entry 축: `usher`가 컨트랙트 주소
2. Participant 축: learner/usher가 wake+shade 모듈에서 일치
3. Returndata 축: cap-revert 관찰, oversize/bounded capture, 해시/사이즈 일치
4. Transient 축: nonce/flag/state mark 완료 (`successMask == 0x0F` 등)
5. Coupling 축: wake/shade 간 라우트 마크 교차값 모두 유효

## Important Behavioral Observations

- `Challenge.register()`가 내부에서 `this.registerLearner()`/`this.initializeLearner()`를 호출해 같은 tx의 `tx.origin`으로 learner 환경을 즉시 구성함 (source/Challenge.sol:13-15).
- `AfterimageFactory.deploy()`는 외부에 열려 있으나, 챌린지 검증에 사용되는 주소 매핑은 `AfterimageTransit._init`에서만 세팅됨 (source/AfterimageFactory.sol:18-36, source/AfterimageTransit.sol:34-39).
- `AfterimageReturndata.tasteWake()`는 의도적으로 oversize returndata를 self-call 경로에서 cap 초과 revert시키고 `sawCapRevert`를 true로 만들도록 설계됨 (source/AfterimageReturndata.sol:98-107, source/AfterimageReturndata.sol:194-212).
- `AfterimageTransient`는 `AfterimageHarness`를 사용해 transient storage의 sticky/revert/cleanup 관찰을 단계적으로 증명함 (source/AfterimageTransient.sol:70-149, source/AfterimageHarness.sol:12-45).

## Initial Hypotheses (Unverified)

### H-01 (Unverified)

`tx.origin` 기반 인증은 일반 보안 관점에서 약하지만, 본 문제에서는 오히려 의도된 퍼즐 제약(learner EOA + usher contract 강제)으로 사용된다. 실제 취약점 여부는 다음 단계에서 "우회 가능한 EntryPoint 존재"를 코드 단위로 확인해야 한다.

### H-02 (Unverified)

`usher` 고정이 양 모듈에서 독립적으로 진행되므로, 호출 순서/호출자 분리로 인한 상태 오염 가능성이 있을 수 있다. 다만 `_participantAnchor`가 최종 일치성을 강제하므로 실질 악용 가능성은 추가 검증 필요.

### H-03 (Unverified)

`register()` 선점(첫 호출자만 challenger 고정)으로 인해 멀티유저 환경에서는 DoS 성격의 선점 리스크가 존재한다. 단일 CTF 인스턴스에서는 설계 의도일 가능성이 높아 FP 가능성이 있다.

## Open Questions for Phase 2

- `learnerRouteOnly` + `_bindOperator` 조합을 깨는 현실적 우회 경로가 존재하는가?
- `routeAnchor` 각 축을 만족시키는 최소 호출 시퀀스는 무엇인가?
- `register` 선점 및 `tx.origin` 의존성이 실제 exploitability(타인 solve 차단)로 이어지는가?
