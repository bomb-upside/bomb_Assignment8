# Initial Observations — upside-4-necromancer

## Scope and Source Mapping
- Requested path `challenges/upside-4-necromancer/source/` is currently absent in this workspace.
- Analysis was performed from `challenges/upside-4-necromancer-codex/source/` and outputs are written to `challenges/upside-4-necromancer/notes/`.

## File Structure and Contract Roles
- `Challenge.sol`: challenge wrapper, first-caller registration lock, final `isSolved()` check.
  - Evidence: `challenges/upside-4-necromancer-codex/source/Challenge.sol:6-19`
- `BaseChallenge.sol`: common lifecycle (`registerLearner -> initializeLearner -> solve`) keyed by `tx.origin`.
  - Evidence: `challenges/upside-4-necromancer-codex/source/BaseChallenge.sol:21-51`
- `Necromancer.sol`: orchestrator that deploys and initializes 4 components (`Vault/Packed/Archive/Desk`) and verifies by desk closure note.
  - Evidence: `challenges/upside-4-necromancer-codex/source/Necromancer.sol:36-62`
- `NecromancerRoute.sol`: shared gate requiring `tx.origin == learner` and `msg.sender` to be a contract.
  - Evidence: `challenges/upside-4-necromancer-codex/source/NecromancerRoute.sol:18-23`
- `NecromancerVault.sol`: root/ledger observation stages, emits `observationDigest`.
  - Evidence: `challenges/upside-4-necromancer-codex/source/NecromancerVault.sol:44-93`
- `NecromancerPacked.sol`: pivot/target staging+commit around packed mid-field, depends on vault observation.
  - Evidence: `challenges/upside-4-necromancer-codex/source/NecromancerPacked.sol:58-150`
- `NecromancerArchive.sol`: marker/payload survey -> archive -> rehydrate -> synchronize flow, depends on vault+packed.
  - Evidence: `challenges/upside-4-necromancer-codex/source/NecromancerArchive.sol:57-179`
- `NecromancerDesk.sol`: final review/bridge/lane/sync/settle flow, produces `closureNote` used by verifier.
  - Evidence: `challenges/upside-4-necromancer-codex/source/NecromancerDesk.sol:65-192`
- `NecromancerBundle.sol`: helper read-only aggregator for route completion.
  - Evidence: `challenges/upside-4-necromancer-codex/source/NecromancerBundle.sol:32-46`

## Success Condition (`isSolved`)
- External success condition: `challenger != address(0) && solvedByLearner[challenger]`.
  - Evidence: `Challenge.sol:17-19`
- `solvedByLearner[learner]` becomes `true` only when `solve()` passes `_verify`.
  - Evidence: `BaseChallenge.sol:40-50`
- Necromancer `_verify` only checks that all component addresses exist and `desk.closureNote(learner) != 0`.
  - Evidence: `Necromancer.sol:58-62`

## Key Observations (Phase-1)
- Lifecycle identity relies on `tx.origin`, not `msg.sender`, across registration/init/solve and all route-guarded component calls.
  - Evidence: `BaseChallenge.sol:22,27,41`, `NecromancerRoute.sol:20-21`
- Component functions are intentionally callable only through contracts (`msg.sender.code.length > 0`) with matching learner origin.
  - Evidence: `NecromancerRoute.sol:20-22`
- Most stage checks are deterministic digest checks over known on-chain values + `msg.sender`; this suggests the problem is likely about sequencing and caller identity rather than secrecy.
  - Evidence: `Vault.sol:47-50,61-63,75-88`, `Packed.sol:67-69,87-89,109-111,129-131`, `Archive.sol:72-75,85-88,99-101,118-131`, `Desk.sol:88-90,105-117,127-130,141-143,156-167`
- `Desk.syncDesk()` performs raw `sstore(6, caller())`, while closure checks use both `displayOperator` and `_activeOperator`; this is a high-priority storage/control consistency point for next phase.
  - Evidence: `Desk.sol:144-149`, `Desk.sol:176-177`, `Desk.sol:153-157`

## Initial Hypotheses (Unverified)
- H1 (Control-state mismatch): `syncDesk()` storage write may alter a different variable than intended, causing or bypassing final closure constraints.
- H2 (Route trust boundary): using `tx.origin` as trust anchor may enable contract-orchestrated privilege bridging between stages.
- H3 (First-caller lock): `Challenge.register()` allows only first registrant globally, enabling griefing/denial for later users.

## Next Validation Steps
- Build full 6-axis model with concrete entrypoints and attack-surface table.
- Convert hypotheses into scenario candidates (with entrypoints) for Skill 2 static validation.
