# Initial Observations: upside-4-envelope-enigma

## Scope and Read Order

- Read order applied: `Challenge.sol` -> `Controller.sol` -> facet contracts -> interfaces -> challenge `README.md`.
- Source directory is treated as read-only per repository rule.

## File Structure and Roles

- `source/Challenge.sol`: challenge bootstrap + success condition + controller exposure.
- `source/Controller.sol`: diamond proxy/fallback dispatcher and selector table storage.
- `source/facets/DiamondCutFacet.sol`: facet add/replace/remove entrypoint (`diamond_facet_cut`).
- `source/facets/OwnershipFacet.sol`: owner query/transfer.
- `source/facets/MessageVaultFacet.sol`: ETH vault, envelope staging, and `only_sendMsg` delegatecall execution.
- `source/facets/OpsTicketFacet.sol`: ticket lifecycle and ops score.
- `source/facets/FeeQuoteFacet.sol`: quote lifecycle and quote points.

## Success Condition (`isSolved`)

- Registration is mandatory: `challenger != address(0)` (`source/Challenge.sol:131-133`).
- Solver must become current controller owner (`source/Challenge.sol:133-136`).
- Solver EOA balance must be at least `10 ether` (`source/Challenge.sol:134-136`).

## Deployment/Initial State Observations

- `Challenge` constructor deploys facets and `Controller` with `5 ether` (`source/Challenge.sol:30-37`).
- It installs facet selectors through `diamond_facet_cut` call routed via controller (`source/Challenge.sol:39-117`).
- It deposits additional `5 ether` into vault accounting and sets fee to `8000` bps (`source/Challenge.sol:119-120`).
- Ownership is transferred to deployer EOA at the end of constructor (`source/Challenge.sol:121`).
- Controller fallback delegates every registered selector into facet code using controller storage context (`source/Controller.sol:53-77`).

## Initial Attack Surface Highlights

- High-risk boundary: `MessageVaultFacet.only_sendMsg(bytes)` creates a contract from user bytes and `delegatecall`s into it (`source/facets/MessageVaultFacet.sol:284-321`).
- Owner-only controls exist for `diamond_facet_cut`, `transferOwnership`, and `setFee` (`source/facets/DiamondCutFacet.sol:41-47`, `source/facets/OwnershipFacet.sol:28-33`, `source/facets/MessageVaultFacet.sol:370-379`).
- Envelope flow introduces many state/digest gates before `only_sendMsg` can run (`source/facets/MessageVaultFacet.sol:156-281`, `source/facets/MessageVaultFacet.sol:602-729`).

## Initial Hypotheses (Unverified)

- H-01 (Unverified): attacker may satisfy ticket/quote/envelope chain and reach `only_sendMsg`, then use delegatecall context to overwrite diamond owner storage slot.
- H-02 (Unverified): balance-invariance check in `only_sendMsg` blocks direct ETH transfer during payload execution, but does not inherently block privileged storage mutation (`contractOwner`, vault balances/fee).
- H-03 (Unverified): once ownership is gained, attacker can invoke privileged paths (`diamond_facet_cut` or `transferOwnership`) to finalize control and complete `isSolved` preconditions.

## Open Questions

- Exact feasible payload constraints for `validateMessage` fixed offsets and symbol check (`source/facets/MessageVaultFacet.sol:414-445`).
- Whether state changes needed for `10 ether` balance can be achieved without violating `only_sendMsg` balance equality (`source/facets/MessageVaultFacet.sol:308-324`).
- Whether any unintentionally exposed selector/path exists due to overloaded function patterns and selector registration choices (`source/Challenge.sol:62-115`).
