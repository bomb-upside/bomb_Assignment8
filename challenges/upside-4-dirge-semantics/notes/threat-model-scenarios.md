# Threat Model & Scenarios: upside-4-dirge-semantics

## 6-Axis Classification

### Actor
- Actor: First caller EOA / challenger
  - Privilege: Becomes the sole `challenger` recorded by `Challenge.register()` and the learner identity for all base functions through `tx.origin`.
  - Evidence: `Challenge.sol:9-14`, `Challenge.sol:17-18`, `BaseChallenge.sol:21-27`, `BaseChallenge.sol:40-42`.
- Actor: Attacker-controlled contract conductor
  - Privilege: Required caller form for all meaningful route functions because `learnerRouteOnly` requires `tx.origin == learner` and `msg.sender` to be a contract distinct from that origin.
  - Evidence: `DirgeRoute.sol:18-23`.
- Actor: Factory
  - Privilege: Deploys and initializes per-learner modules and bundle during `DirgeSemantics._init()`.
  - Evidence: `DirgeSemantics.sol:35-40`, `DirgeFactory.sol:10-29`.
- Actor: Probe contract
  - Privilege: Trusted revert-semantics oracle for `DirgeRevert`; panic/custom-error behavior directly drives state transitions.
  - Evidence: `DirgeRevert.sol:47-80`, `184-220`; `DirgeProbe.sol:7-12`.

### Entity
- Entity: `Challenge`
  - Role: Single-user harness and public solve wrapper.
  - Boundary: First `register()` caller permanently sets `challenger`.
  - Evidence: `Challenge.sol:9-18`.
- Entity: `BaseChallenge`
  - Role: Generic learner registration, initialization, and solve bookkeeping keyed by `tx.origin`.
  - Boundary: No ownership role; any caller can invoke functions, but learner identity is forced to `tx.origin`.
  - Evidence: `BaseChallenge.sol:21-50`.
- Entity: `DirgeSemantics`
  - Role: Challenge-specific initializer and verifier dispatcher.
  - Boundary: Trusts its own factory output and the bundle's read-only verification result.
  - Evidence: `DirgeSemantics.sol:19-20`, `35-47`.
- Entity: `DirgeArithmetic`
  - Role: Arithmetic path state machine, including checked increment, unchecked overflow path, and final crown gate.
  - Boundary: Route-restricted to contract callers representing the learner.
  - Evidence: `DirgeArithmetic.sol:50-159`, `DirgeRoute.sol:18-23`.
- Entity: `DirgeRevert`
  - Role: Exception-semantics path state machine built around panic/custom error observation.
  - Boundary: Also route-restricted and tightly coupled to arithmetic state plus the expected probe address.
  - Evidence: `DirgeRevert.sol:41-220`, `DirgeRoute.sol:18-23`.
- Entity: `DirgeBundle`
  - Role: Read-only aggregate verifier that compresses many module conditions into a single nonzero anchor.
  - Boundary: Trusts external view state from arithmetic/revert modules.
  - Evidence: `DirgeBundle.sol:23-141`.
- Entity: `DirgeProbe`
  - Role: Deterministic semantic oracle for overflow panic and custom error behavior.
  - Boundary: Called by `DirgeRevert` via low-level call and typed interface call.
  - Evidence: `DirgeRevert.sol:184-220`, `DirgeProbe.sol:7-12`.

### Asset
- Asset: `solvedByLearner[challenger]`
  - Impact: Directly controls `Challenge.isSolved()`.
  - Evidence: `Challenge.sol:17-18`, `BaseChallenge.sol:45-50`.
- Asset: `DirgeBundle.routeAnchor(learner)`
  - Impact: Direct verification output; must be nonzero for `_verify()` to succeed.
  - Evidence: `DirgeSemantics.sol:43-47`, `DirgeBundle.sol:23-43`.
- Asset: Arithmetic-side progression state
  - Components: `emberLatch`, `ashLatch`, `choirNote`, `hushLatch`, `ashCrest`, `checkedCallCount`, `uncheckedCallCount`, `ashTurns`, `ashUsed`, `ashCrestRaised`, `emberCrowned`, `emberLoad`.
  - Impact: Required by `_arithmeticAnchor()`.
  - Evidence: `DirgeBundle.sol:62-88`, `DirgeArithmetic.sol:18-37`.
- Asset: Revert-side progression state
  - Components: `heardBrass`, `heardVelvet`, `brassExact`, `rawChorus`, `typedChorus`, `velvetPair`, `versePair`, `hushed`, `brassCode`, `brassNote`, `velvetNote`, `chorusNote`, `scoreNote`, `hushNote`, `codaNote`, `lastOracle`.
  - Impact: Required by `_revertAnchor()` and `_couplingAnchor()`.
  - Evidence: `DirgeBundle.sol:90-141`, `DirgeRevert.sol:19-39`.
- Asset: Learner identity split across `tx.origin` and `msg.sender`
  - Impact: Controls who can progress the route and what caller shape is admissible.
  - Evidence: `BaseChallenge.sol:21-42`, `DirgeRoute.sol:18-23`.

### Flow
- Flow: `register()` -> `registerLearner()` -> `initializeLearner()` -> `_init()` -> `factory.deploy()`
  - Effect: First caller EOA gets a per-learner arithmetic module, revert module, probe, and bundle.
  - Evidence: `Challenge.sol:9-15`, `BaseChallenge.sol:21-38`, `DirgeSemantics.sol:35-40`, `DirgeFactory.sol:10-29`.
- Flow: Attacker contract calls `DirgeArithmetic.hum()` first
  - Effect: Binds `conductor` and seeds the initial arithmetic latches/notes.
  - Evidence: `DirgeArithmetic.sol:50-58`, `166-176`.
- Flow: Attacker contract progresses arithmetic path through `laceEmber()` -> `ringEmber()` and `laceAsh()` -> `ringAsh()`
  - Effect: Produces checked and unchecked arithmetic state, including overflow-derived `ashTurns`.
  - Evidence: `DirgeArithmetic.sol:60-132`.
- Flow: Attacker contract progresses revert path through `sipBrass()` / `sipVelvet()` -> `braidStatic()` -> `echoBrass()` / `echoVelvet()` -> `weighVerse()` -> `hushVerse()`
  - Effect: Converts observed panic/custom-error semantics plus arithmetic state into verifier-facing revert notes and hush state.
  - Evidence: `DirgeRevert.sol:47-160`, `184-220`.
- Flow: Final arithmetic closure via `crownEmber()`
  - Effect: Requires `DirgeRevert(choir).hushed()` and `codaNote()` before setting `ashCrestRaised` and `emberCrowned`.
  - Evidence: `DirgeArithmetic.sol:134-159`.
- Flow: `solve()` -> `_verify()` -> `DirgeBundle.routeAnchor(learner)`
  - Effect: Marks learner solved if all bundled predicates are satisfied.
  - Evidence: `BaseChallenge.sol:40-50`, `DirgeSemantics.sol:43-47`, `DirgeBundle.sol:23-141`.

### Status
- Status: Single challenger slot
  - Rule: `Challenge.register()` can run only once because it requires `challenger == address(0)`.
  - Evidence: `Challenge.sol:9-11`.
- Status: Learner must be registered before initialization and initialized before solve.
  - Evidence: `BaseChallenge.sol:26-29`, `40-43`.
- Status: Route functions require a contract caller and the learner EOA as `tx.origin`.
  - Evidence: `DirgeRoute.sol:18-23`.
- Status: Arithmetic path ordering
  - Rule: `hum()` must precede both lace functions; `ringEmber()` and `ringAsh()` each allow only one execution; `crownEmber()` requires both arithmetic legs, overflow use, `ashTurns > 0`, choir set, and `hushed == true`.
  - Evidence: `DirgeArithmetic.sol:50-58`, `60-72`, `74-86`, `88-105`, `107-132`, `134-159`.
- Status: Revert path ordering
  - Rule: brass and velvet must be observed before `braidStatic()`, both typed/raw pairs must complete before `weighVerse()`, and `versePair` must complete before `hushVerse()`.
  - Evidence: `DirgeRevert.sol:47-62`, `64-80`, `82-94`, `96-129`, `131-160`.

### Control
- Control: `tx.origin`-based learner identity
  - Weakness: Identity is not `msg.sender`-bound; the system explicitly trusts an EOA origin while delegating operational steps to any contract that origin drives.
  - Evidence: `Challenge.sol:11-14`, `BaseChallenge.sol:21-27`, `40-42`, `DirgeRoute.sol:18-23`.
- Control: Contract-only route gate
  - Weakness: This is meant as a restriction, but it also forces the solver into an attacker-controlled contract that can compute and sequence every memo/clue on-chain.
  - Evidence: `DirgeRoute.sol:18-23`.
- Control: Probe trust
  - Weakness: `DirgeRevert` uses low-level calls and typed calls to a trusted probe contract, then derives semantic state from returndata shape and revert selectors.
  - Evidence: `DirgeRevert.sol:184-220`.
- Control: Public initialization helpers on modules
  - Weakness: `initialize()` and `inviteChoir()` are externally callable and carry no caller authorization checks beyond one-time state assumptions.
  - Evidence: `DirgeArithmetic.sol:39-48`, `DirgeRevert.sol:41-45`.

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | `Challenge` | `external` | First caller permanently becomes `challenger`; auto-registers and auto-initializes learner |
| `registerLearner()` | `BaseChallenge` | `external` | Public; learner identity forced to `tx.origin` |
| `initializeLearner()` | `BaseChallenge` | `external` | Public; seeds and deploys learner-specific modules once |
| `solve()` | `BaseChallenge` | `external` | Public; sets `solvedByLearner[tx.origin]` if bundle verification passes |
| `routeAnchor(address)` | `DirgeBundle` | `external view` | Final verifier surface summarizing all required states |
| `hum()` | `DirgeArithmetic` | `external` | First meaningful arithmetic step; binds conductor |
| `laceEmber()` | `DirgeArithmetic` | `external` | Stages checked arithmetic path with memo validation |
| `laceAsh()` | `DirgeArithmetic` | `external` | Stages unchecked arithmetic path with memo validation |
| `ringEmber()` | `DirgeArithmetic` | `external` | Finalizes checked path and sets `emberLoad` |
| `ringAsh()` | `DirgeArithmetic` | `external` | Finalizes unchecked path and can increment `ashTurns` on overflow |
| `crownEmber()` | `DirgeArithmetic` | `external` | Final arithmetic gate; depends on `DirgeRevert(choir).hushed()` |
| `sipBrass()` | `DirgeRevert` | `external` | Observes panic selector/code via low-level call to probe |
| `sipVelvet()` | `DirgeRevert` | `external` | Observes custom-error selector/code via low-level call to probe |
| `braidStatic()` | `DirgeRevert` | `external` | Converts raw observations into `chorusNote` |
| `echoBrass()` | `DirgeRevert` | `external` | Typed panic catch path |
| `echoVelvet()` | `DirgeRevert` | `external` | Typed custom-error path |
| `weighVerse()` | `DirgeRevert` | `external` | Requires arithmetic state convergence and probe success return path |
| `hushVerse()` | `DirgeRevert` | `external` | Final revert-side gate before arithmetic crown |
| `triggerPanic()` | `DirgeProbe` | `external pure` | Overflow panic for `type(uint256).max`, normal return otherwise |
| `triggerCustom()` | `DirgeProbe` | `external pure` | Deterministic custom error producer |

## Scenario Candidates

### S-01
> Due to `solve()` being publicly callable and `_verify()` depending only on learner-specific module state, an attacker-controlled contract can act on the arithmetic and revert modules via `hum`, `laceEmber`, `laceAsh`, `ringEmber`, `ringAsh`, `sipBrass`, `sipVelvet`, `braidStatic`, `echoBrass`, `echoVelvet`, `weighVerse`, `hushVerse`, and `crownEmber`, then impact `solvedByLearner[challenger]` via `solve()`.

- EntryPoint: `Challenge.register()`, `DirgeArithmetic.*`, `DirgeRevert.*`, `BaseChallenge.solve()`
- Pattern: 01 Actor -> Entity -> Asset
- Status: Unverified
- Evidence:
  - `solve()` marks the learner solved when `_verify()` passes: `BaseChallenge.sol:40-50`.
  - `_verify()` depends only on `DirgeBundle.routeAnchor(learner)`: `DirgeSemantics.sol:43-47`.
  - `routeAnchor()` depends only on module state, not balances or signatures: `DirgeBundle.sol:23-141`.

### S-02
> Due to `tx.origin` being treated as learner identity while operational authority is granted to any contract caller under that origin, an attacker-controlled contract can perform actions reserved for the learner route via `hum`, `laceEmber`, `laceAsh`, `ringEmber`, `ringAsh`, `sipBrass`, and related progression functions, and impact final solve state.

- EntryPoint: `DirgeArithmetic.hum()`, `DirgeArithmetic.laceEmber()`, `DirgeArithmetic.laceAsh()`, `DirgeRevert.sipBrass()`, `DirgeRevert.sipVelvet()`
- Pattern: 02 Actor privilege separation violation
- Status: Unverified
- Evidence:
  - `learnerRouteOnly` requires `tx.origin == learner` but also requires a separate contract sender: `DirgeRoute.sol:18-23`.
  - The harness and base layer likewise bind learner identity to `tx.origin`: `Challenge.sol:11-14`, `BaseChallenge.sol:21-27`, `40-42`.

### S-03
> Due to `DirgeSemantics` trusting `DirgeBundle.routeAnchor()` as the sole semantic proof, an attacker-controlled contract can manipulate `DirgeArithmetic` and `DirgeRevert` via their public route functions to cause `DirgeBundle` to impact `solvedByLearner` through `solve()`.

- EntryPoint: `BaseChallenge.solve()` after state preparation through module entrypoints
- Pattern: 03 Forced control between entities
- Status: Unverified
- Evidence:
  - `DirgeSemantics._verify()` returns `DirgeBundle(bundle).routeAnchor(learner) != 0`: `DirgeSemantics.sol:43-47`.
  - `DirgeBundle` trusts external view state from arithmetic/revert modules: `DirgeBundle.sol:62-141`.

### S-04
> Due to `ringAsh()` using unchecked addition and treating wraparound as progression state, an attacker-controlled contract can act on the arithmetic route via `laceAsh()` and `ringAsh()` and impact `ashTurns`, `ashUsed`, `ashCrest`, and ultimately final verification.

- EntryPoint: `DirgeArithmetic.laceAsh()`, `DirgeArithmetic.ringAsh()`
- Pattern: 04 Control / Status conflict
- Status: Unverified
- Evidence:
  - `ringAsh()` performs unchecked `counter += stagedAsh` and increments `ashTurns` when `afterCounter < beforeCounter`: `DirgeArithmetic.sol:115-126`.
  - Final verification explicitly requires `uncheckedCallCount > 0`, `ashUsed == true`, and `ashTurns > 0`: `DirgeBundle.sol:69-85`.

### S-05
> Due to `DirgeRevert` accepting untrusted revert and returndata semantics from the external probe contract, an attacker-controlled contract can act on the revert route via `sipBrass()`, `sipVelvet()`, `echoBrass()`, `echoVelvet()`, and `weighVerse()` and impact verifier-facing notes and hush state.

- EntryPoint: `DirgeRevert.sipBrass()`, `DirgeRevert.sipVelvet()`, `DirgeRevert.echoBrass()`, `DirgeRevert.echoVelvet()`, `DirgeRevert.weighVerse()`
- Pattern: 05 Trust Boundary crossing
- Status: Unverified
- Evidence:
  - `DirgeRevert` uses low-level calls to `oracle` and decodes selectors / panic codes from returndata: `DirgeRevert.sol:184-204`.
  - `DirgeRevert` also uses typed `try/catch Panic(uint256)` against the same external probe: `DirgeRevert.sol:206-215`.
  - The resulting notes and flags are consumed directly by `DirgeBundle._revertAnchor()` and `_couplingAnchor()`: `DirgeBundle.sol:90-141`.

## Quarantine

### Q-01 — Re-initialization / pre-initialization takeover of module instances
Issue: `DirgeArithmetic.initialize()`, `DirgeRevert.initialize()`, and `inviteChoir()` are externally callable and weakly protected.
Reason for quarantine: No reachable EntryPoint was found from the challenge harness to attacker-useful instances after factory deployment, because the factory initializes and wires fresh instances in the same call path.
Revisit if: dynamic analysis finds a path to call these functions on learner-owned module instances before or instead of the factory initialization sequence.

## Overall Phase 1 Assessment
- The challenge surface is fully public but strongly order-dependent.
- The dominant battleground is not access to hidden state; it is satisfying a complex semantic choreography under the `tx.origin == learner` plus `msg.sender is contract` split.
- The most promising Phase 2 directions are:
  - whether all clue/memo values can be derived on-chain without any hidden data,
  - whether a single attacker contract can serve as the shared `conductor` for both modules,
  - and whether the unchecked overflow requirement in `ringAsh()` creates any shortcut or unintended state compression.
