# Static Analysis Findings: upside-4-rollapp-sequencer

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | `handleState`, `updateState`, `execState`, `getCommitments` | RollApp | `tx.origin`-bound identity and storage keying can create caller-context confusion and phishing-style delegation risk (authorization by origin, not immediate caller) | `RollApp.sol:39`, `RollApp.sol:48`, `RollApp.sol:80`, `RollApp.sol:98` | S-01, S-05 | Unverified |
| 2 | `initialize` | StateStorage | Non-standard initializer guard: after initialization, owner can still reinitialize contract pointers (`RollApp`, `Sequencer`) | `StateStorage.sol:35-42` | S-02 | Unverified |
| 3 | `execState` | RollApp | Arbitrary low-level external call sink from finalized state (`address(_execStateData._dst).call`) with no reentrancy guard; trust boundary depends on prior proof constraints | `RollApp.sol:57-58` | S-03, S-05 | Unverified |
| 4 | `execState` + stage callbacks | RollApp + ChallengeApp | Route execution can reach solve-critical callbacks (`prime/cache/arm/reveal/recvRollAppData`) if state hash corresponds to challenge-seeded route states | `RollApp.sol:57-58`, `ChallengeApp.sol:177-205`, `ChallengeApp.sol:473-475` | S-03, S-04 | Unverified |

## Entry Point List

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| `register()` | ChallengeApp | external | yes (`_seedChallengeState` -> sequencer/storage) | `isInitialized` + EOA-only (`msg.sender == tx.origin`) |
| `bindPrimeManifest(bytes32)` | ChallengeApp | external | no | `_activeManifestLearner` + note/mask checks |
| `bindCacheManifest(bytes32)` | ChallengeApp | external | no | `_activeManifestLearner` + note/mask checks |
| `bindArmManifest(bytes32)` | ChallengeApp | external | no | `_activeManifestLearner` + note/mask checks |
| `bindRevealManifest(bytes32)` | ChallengeApp | external | no | `_activeManifestLearner` + note/mask checks |
| `sealRouteManifest(bytes32)` | ChallengeApp | external | no | `_activeManifestLearner` + note/mask checks |
| `stageRouteWindow(bytes32)` | ChallengeApp | external | no | `_activeManifestLearner` + full-manifest precondition |
| `sealRouteWindow(bytes32)` | ChallengeApp | external | no | `_activeManifestLearner` + staged-window precondition |
| `primeRollAppData(bytes32)` | ChallengeApp | external | no | `onlyRollApp` + strict stage checks in `_applyRouteStage` |
| `cacheRollAppData(bytes32)` | ChallengeApp | external | no | `onlyRollApp` + strict stage checks |
| `armRollAppData(bytes32)` | ChallengeApp | external | no | `onlyRollApp` + strict stage checks |
| `revealRollAppData(bytes32)` | ChallengeApp | external | no | `onlyRollApp` + strict stage checks |
| `recvRollAppData(bytes32)` | ChallengeApp | external | no | `onlyRollApp` + strict stage checks |
| `routeRollAppData(bytes32)` | ChallengeApp | external view | no | `onlyRollApp` |
| `isSolved()` | ChallengeApp | external view | no | none |
| `getRoot(bytes32[])` | ChallengeApp | public pure | no | none |
| `getProof(bytes32[],uint256)` | ChallengeApp | public pure | no (always reverts) | none |
| `hashLeafPairs(bytes32,bytes32)` | ChallengeApp | public pure | no | none |
| `log2ceil(uint256)` | ChallengeApp | public pure | no | none |
| `log2ceilBitMagic(uint256)` | ChallengeApp | public pure | no | none |
| `handleState(State)` | RollApp | external | yes (`sequencer.compressStateCommitments`) | none |
| `updateState(State,bytes32[])` | RollApp | external | yes (`sequencer.compressStateCommitments`, `stateStorage.getMerkleProofRoot`) | none |
| `execState(bytes32)` | RollApp | external | yes (`sequencer.formatData`, low-level `.call`) | none |
| `getCommitments(bytes32)` | RollApp | external view | no | none |
| `compressStateCommitments(State)` | Sequencer | external view | no | none |
| `validateState(State)` | Sequencer | public view | yes (`stateStorage.getStateNonce`) | none |
| `formatData(bytes)` | Sequencer | external pure | no | none |
| `setMerkleProofRoot(bytes32)` | Sequencer | external | yes (`stateStorage.setMerkleProofRoot`) | `onlyOwner` |
| `setStateCommitments(State[])` | Sequencer | external | yes (`stateStorage.setStateCommitments`) | `onlyOwner` |
| `setRollApp(address)` | Sequencer | external | no | `onlyOwner` |
| `getStateCommitments()` | Sequencer | external view | yes (`stateStorage.getStateCommitments`) | none |
| `getMerkleProofRoot()` | Sequencer | external view | yes (`stateStorage.getMerkleProofRoot`) | none |
| `getStateNonce()` | Sequencer | external view | yes (`stateStorage.getStateNonce`) | none |
| `getStateInitialized()` | Sequencer | external view | yes (`stateStorage.getStateInitialized`) | none |
| `initialize(address,address)` | StateStorage | public | no | weak guard (`state_initialized && owner check`) |
| `setStateCommitments(bytes32[])` | StateStorage | public | no | `onlyAuthorized` |
| `setMerkleProofRoot(bytes32)` | StateStorage | public | no | `onlyAuthorized` |
| `setStateNonce(uint256)` | StateStorage | public | no | `onlyAuthorized` |
| `getStateCommitments()` | StateStorage | external view | no | none |
| `getMerkleProofRoot()` | StateStorage | external view | no | none |
| `getStateInitialized()` | StateStorage | external view | no | none |
| `getStateNonce()` | StateStorage | external view | no | none |

## End-to-End Path Traces

### S-01: `tx.origin`-based actor-to-asset reachability
Path:
1. User (EOA) can call `RollApp.handleState/updateState/execState` directly or through an intermediate contract.
2. Learner identity is always derived from `tx.origin`, not `msg.sender`.
3. State/commitment/finalization maps are keyed by that origin.
4. Stage completion still requires challenge-side identity and state gates.

Static result:
- Reachable: origin-based state mutation in RollApp (`RollApp.sol:39`, `RollApp.sol:48`, `RollApp.sol:80`).
- Breakpoint for non-challenger attacker: `ChallengeApp` requires `tx.origin == challenger` and exact stage conditions (`ChallengeApp.sol:583-587`, `ChallengeApp.sol:461-468`).

Asset impact:
- Potential context confusion risk exists.
- Direct unauthorized solve by third-party non-challenger is blocked by challenger-bound checks.

### S-02: Privilege separation via initializer
Path:
1. Attempt to call `StateStorage.initialize` to rewrite trusted pointers.
2. Check logic allows calls when not initialized; after init only owner can proceed.

Static result:
- Weakness present in code form: owner can reinitialize (`StateStorage.sol:35-42`).
- Breakpoint in deployed challenge path: `ChallengeApp` constructor initializes storage immediately (`ChallengeApp.sol:66-71`), and owner of `StateStorage` is `ChallengeApp` (created via `new`), not arbitrary EOA (`StateStorage.sol:31-33`).
- No public forwarding function in `ChallengeApp` to invoke `StateStorage.initialize` post-deploy.

Asset impact:
- Architecture smell is present; practical attacker reachability appears blocked in this codebase.

### S-03: Forced control (RollApp -> ChallengeApp callbacks)
Path:
1. Call `RollApp.updateState(state, proof)` to store finalized state hash (`RollApp.sol:65-95`).
2. Call `RollApp.execState(stateHash)` to execute decoded calldata on `_dst` (`RollApp.sol:54-58`).
3. If `_dst == ChallengeApp` and selector corresponds to stage callback, `onlyRollApp` passes because caller is RollApp (`ChallengeApp.sol:228-233`).

Static result:
- End-to-end callback path exists by design.
- Additional gating remains: `_applyRouteStage` enforces challenger identity, expected salts/digests, manifest/window anchors (`ChallengeApp.sol:460-467`).

Asset impact:
- Path can reach solve bit setter at final stage (`ChallengeApp.sol:473-475`).
- This appears to be intended challenge route, not automatically a bug.

### S-04: Control/status conflict bypass attempt
Path:
1. Try out-of-order manifest or route-window calls.
2. Try stage callback without full manifest/window anchors.

Static result:
- Manifest progression is strictly mask-gated (`ChallengeApp.sol:597-599`).
- Stage callbacks enforce exact required mask + expected digest + expected salt + final anchors (`ChallengeApp.sol:461-467`).
- Any mismatch reverts with `InvalidSolution` (`ChallengeApp.sol:468`).

Asset impact:
- No direct static evidence of order-bypass in current state-machine checks.

### S-05: Trust boundary crossing via untrusted input
Path:
1. Submit externally controlled `state/proof` to `updateState`, or `state` to `handleState`.
2. Execute finalized state through `execState` low-level call.

Static result:
- Trust boundary crossing exists (`RollApp.sol:57-58`).
- `updateState` path is anchored to merkle root from `StateStorage` (`RollApp.sol:86`), and root/commitments are seeded from challenge setup (`ChallengeApp.sol:355-369`).
- `handleState` does not finalize executable state; only sets commitment flag (`RollApp.sol:43-45`).

Asset impact:
- Arbitrary execution potential is constrained by proof/root and stage checks.
- Further dynamic verification required to determine exploitability.

## Dead Ends

### D-01: Direct external callback invocation into solve stages
- Reason: `onlyRollApp` blocks direct attacker calls.
- Evidence: `ChallengeApp.sol:177-205`, `ChallengeApp.sol:228-233`.

### D-02: Proof oracle usage from `ChallengeApp.getProof`
- Reason: function always reverts (`ProofOracleDisabled`).
- Evidence: `ChallengeApp.sol:245-253`.

### D-03: Non-challenger trying to complete manifest/window and stage chain
- Reason: `_activeManifestLearner` and `_applyRouteStage` enforce `tx.origin == challenger`.
- Evidence: `ChallengeApp.sol:583-587`, `ChallengeApp.sol:461-463`.

### D-04: Arbitrary outsider reinitializing StateStorage post-deploy
- Reason: once initialized in constructor flow, non-owner reinitialize reverts; owner is contract context.
- Evidence: `ChallengeApp.sol:66-71`, `StateStorage.sol:31-37`.

## Coverage Checklist
- Reviewed all public/external functions in `ChallengeApp.sol`, `RollApp.sol`, `Sequencer.sol`, `StateStorage.sol`.
- Attempted all scenarios S-01..S-05 from threat model.
- Documented blocked paths and guard lines.
- Identified at least one static path that reaches `isSolved` predicate transition (`recvRollAppData` -> `_rollAppStatesReceived[challenger] = true`) (`ChallengeApp.sol:201-205`, `ChallengeApp.sol:473-475`, `ChallengeApp.sol:211-213`).
