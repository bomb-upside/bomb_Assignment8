# Threat Model & Scenarios: upside-4-envelope-enigma

## 6-Axis Classification

### Actor

- Actor: Challenger EOA (first caller of `register`)
  - Privilege: unprivileged at start, but becomes solver identity for `isSolved`
  - Evidence: `register()` stores `challenger = msg.sender` once (`source/Challenge.sol:124-127`), `isSolved` compares owner with challenger (`source/Challenge.sol:133-136`)

- Actor: Current controller owner (initially deployer)
  - Privilege: can call owner-guarded facet cut / ownership transfer / fee set
  - Evidence: owner checks in `diamond_facet_cut`, `transferOwnership`, `setFee` (`source/facets/DiamondCutFacet.sol:46`, `source/facets/OwnershipFacet.sol:32`, `source/facets/MessageVaultFacet.sol:370-379`)

- Actor: Any external caller through controller fallback
  - Privilege: can invoke any registered selector mapped in diamond storage
  - Evidence: fallback delegates by `msg.sig` to mapped facet (`source/Controller.sol:61-77`)

- Actor: Attacker-controlled runtime code executed by `delegatecall`
  - Privilege: executes in controller storage context if `only_sendMsg` checks pass
  - Evidence: `create` from user bytes and `delegatecall("")` (`source/facets/MessageVaultFacet.sol:311-321`)

### Entity

- Entity: `Challenge`
  - Role: setup + registration + solve verification
  - Evidence: constructor deployment/config and `isSolved` (`source/Challenge.sol:29-122`, `source/Challenge.sol:131-139`)

- Entity: `Controller` (diamond proxy)
  - Role: central dispatcher and shared storage owner
  - Boundary: selector mapping decides callable surface
  - Evidence: shared storage + fallback dispatch (`source/Controller.sol:15-20`, `source/Controller.sol:53-77`)

- Entity: `DiamondCutFacet`
  - Role: mutable selector registry (Add/Replace/Remove)
  - Boundary: only contract owner
  - Evidence: owner check then cut loop (`source/facets/DiamondCutFacet.sol:41-67`)

- Entity: `OwnershipFacet`
  - Role: reads/transfers `contractOwner`
  - Evidence: `owner`, `transferOwnership` (`source/facets/OwnershipFacet.sol:24-34`)

- Entity: `MessageVaultFacet`
  - Role: vault accounting, envelope state machine, arbitrary payload execution entrypoint
  - Evidence: vault functions + envelope functions + `only_sendMsg` (`source/facets/MessageVaultFacet.sol:116-392`, `source/facets/MessageVaultFacet.sol:284-332`)

- Entity: `OpsTicketFacet`
  - Role: ticket lifecycle and ops scoring preconditions
  - Evidence: open/ack/stage/seal/close flow (`source/facets/OpsTicketFacet.sol:52-206`)

- Entity: `FeeQuoteFacet`
  - Role: quote lifecycle and quote scoring preconditions
  - Evidence: request/lock/thread/expiry/expire flow (`source/facets/FeeQuoteFacet.sol:91-455`)

### Asset

- Asset: `contractOwner` in diamond storage
  - Impact: direct ownership equality gate for `isSolved`
  - Evidence: owner read in solve condition (`source/Challenge.sol:133-136`), owner slot in diamond storage (`source/Controller.sol:15-20`)

- Asset: controller ETH balance and withdrawable value path
  - Impact: solver must reach `>=10 ether` EOA balance
  - Evidence: `isSolved` balance check (`source/Challenge.sol:134-136`), withdrawal functions transfer ETH to caller (`source/facets/MessageVaultFacet.sol:128-149`, `source/facets/MessageVaultFacet.sol:334-353`)

- Asset: selector table (`facet_addr_and_selector_pos`)
  - Impact: defines full callable surface and upgrade potential
  - Evidence: mapping used in fallback dispatch (`source/Controller.sol:16`, `source/Controller.sol:61-63`)

- Asset: envelope/ticket/quote digest state
  - Impact: gates access to `only_sendMsg`
  - Evidence: relay/stage/window/dispatch and ticket/quote prerequisite checks (`source/facets/MessageVaultFacet.sol:156-281`, `source/facets/MessageVaultFacet.sol:602-655`)

### Flow

- Flow: Diamond bootstrap
  - `Challenge.constructor` -> `Controller` deploy -> selector registration -> initial deposit/fee/ownership transfer
  - Evidence: (`source/Challenge.sol:37-121`)

- Flow: Ticket lifecycle
  - `openTicket` -> `acknowledgeTicket` -> `stageTicketClosure` -> `sealTicketClosure` -> `closeTicket`
  - Evidence: (`source/facets/OpsTicketFacet.sol:52-206`)

- Flow: Quote lifecycle
  - `requestQuote` -> `lockQuote` -> `commitQuoteThread` -> `stageQuoteExpiry` -> `sealQuoteExpiry` -> `expireQuote`
  - Evidence: (`source/facets/FeeQuoteFacet.sol:91-455`)

- Flow: Envelope lifecycle to execution
  - `bindEnvelopeRelay` -> `stageEnvelope` -> `sealEnvelopeWindow` -> `sealEnvelopeContext` -> `only_sendMsg`
  - Evidence: (`source/facets/MessageVaultFacet.sol:156-332`)

- Flow: Vault balance path
  - `deposit_eth_and_sendMsg`/`deposit_eth_and_sendMsg_For` credit balances -> withdraw functions pay `msg.sender`
  - Evidence: (`source/facets/MessageVaultFacet.sol:116-126`, `source/facets/MessageVaultFacet.sol:355-367`, `source/facets/MessageVaultFacet.sol:128-149`, `source/facets/MessageVaultFacet.sol:334-353`)

### Status

- Status: challenge must be registered once
  - Evidence: `isInitialized` modifier and `initialized` toggle (`source/Challenge.sol:24-27`, `source/Challenge.sol:124-126`)

- Status: ownership initially not challenger-controlled
  - Evidence: ownership handed to deployer in constructor (`source/Challenge.sol:121`)

- Status: envelope execution requires staged/closed/expired prerequisites
  - Evidence: checks for closed ticket, expired quote, relay/window/dispatch digests (`source/facets/MessageVaultFacet.sol:184-209`, `source/facets/MessageVaultFacet.sol:231-307`)

- Status: ticket/quote state progression guarded by per-user ownership and flags
  - Evidence: requester/opener/locked/expired/closed checks (`source/facets/OpsTicketFacet.sol:84-105`, `source/facets/FeeQuoteFacet.sol:129-154`, `source/facets/FeeQuoteFacet.sol:420-423`)

### Control

- Control: privileged operations require `contractOwner`
  - Evidence: owner checks in cut/transfer/setFee (`source/facets/DiamondCutFacet.sol:35-47`, `source/facets/OwnershipFacet.sol:28-33`, `source/facets/MessageVaultFacet.sol:408-411`)

- Control: reentrancy lock on ETH withdraw and payload execution
  - Evidence: `non_re_entrant_before/after` calls (`source/facets/MessageVaultFacet.sol:130-147`, `source/facets/MessageVaultFacet.sol:286-330`, `source/facets/MessageVaultFacet.sol:731-740`)

- Control: envelope payload checks include owner-encoding and symbol signature
  - Evidence: `validateMessage` owner decode + symbol validation (`source/facets/MessageVaultFacet.sol:414-445`)

- Control: post-execution invariant checks only ETH balance equality
  - Evidence: `balanceBefore` and equality check (`source/facets/MessageVaultFacet.sol:308`, `source/facets/MessageVaultFacet.sol:322-324`)

## Attack Surface Summary

| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| `register()` | Challenge | public | one-time challenger registration |
| `isSolved()` | Challenge | view | owner==challenger and challenger balance>=10 ETH |
| `controllerAddress()` | Challenge | view | exposes proxy address |
| `diamond_facet_cut(...)` | DiamondCutFacet via Controller | owner only | adds/replaces/removes selectors |
| `owner()` | OwnershipFacet via Controller | view | reads current owner |
| `transferOwnership(address)` | OwnershipFacet via Controller | owner only | ownership handoff |
| `deposit_eth_and_sendMsg(bytes)` | MessageVaultFacet via Controller | public payable | vault credit by msg.sender |
| `withdraw_eth_and_sendMsg(uint256,bytes)` | MessageVaultFacet via Controller | public | pays msg.sender from vault accounting |
| `withdraw_all_eth_and_sendMsg(bytes)` | MessageVaultFacet via Controller | public | withdraw all sender balance |
| `deposit_eth_and_sendMsg_For(address,bytes)` | MessageVaultFacet via Controller | public payable | credit arbitrary beneficiary |
| `setFee(uint256)` | MessageVaultFacet via Controller | owner only | bounded to 3000..10000 |
| `getFee()/balanceOf()/totalSupply()/getContractBalance()` | MessageVaultFacet via Controller | view | vault/accounting introspection |
| `bindEnvelopeRelay(...)` | MessageVaultFacet via Controller | public | requires ticket closed + quote expired chain |
| `stageEnvelope(uint256,uint256,bytes32,bytes32)` | MessageVaultFacet via Controller | public | marks envelope prepared |
| `sealEnvelopeWindow(bytes32)` | MessageVaultFacet via Controller | public | window digest gate |
| `sealEnvelopeContext(bytes32)` | MessageVaultFacet via Controller | public | dispatch digest gate |
| `only_sendMsg(bytes)` | MessageVaultFacet via Controller | public | create+delegatecall user payload |
| `openTicket/acknowledgeTicket/stageTicketClosure/sealTicketClosure/closeTicket` | OpsTicketFacet via Controller | public | ticket prerequisite state machine |
| `ticketInfo/activeTicketOf/opsScoreOf` | OpsTicketFacet via Controller | view | ops state introspection |
| `requestQuote/quotePreview/lockQuote/commitQuoteThread/stageQuoteExpiry/sealQuoteExpiry/expireQuote` | FeeQuoteFacet via Controller | public | quote prerequisite state machine |
| `quoteInfo/latestQuoteOf/quotePointsOf/threadStageOf` | FeeQuoteFacet via Controller | view | quote state introspection |
| `get_facets/get_facet_func_selectors/facetAddresses/getFacetAddress/supportsInterface` | DiamondLoupeFacet via Controller | view | facet/selector introspection |

## Scenario Candidates

### S-01 (Pattern 01: Actor -> Entity -> Asset)

Due to untrusted payload execution through delegatecall, unauthorized challenger can act on controller storage via `only_sendMsg(bytes)` and impact the `contractOwner` asset.

- EntryPoint: `MessageVaultFacet.only_sendMsg(bytes)`
- Evidence: user-supplied bytes are deployed and delegate-called (`source/facets/MessageVaultFacet.sol:311-321`)
- Impacted Asset: `contractOwner` in diamond storage (`source/Controller.sol:19`)
- Status: Unverified

### S-02 (Pattern 02: Actor privilege separation violation)

Due to indirect privileged-state write opportunity in delegatecall context, unprivileged challenger can perform owner-equivalent control reserved for current owner and impact ownership gate in `isSolved`.

- EntryPoint: `MessageVaultFacet.only_sendMsg(bytes)` after envelope prerequisites
- Evidence: privileged functions require owner (`source/facets/OwnershipFacet.sol:28-33`) but delegatecall executes in same storage context (`source/facets/MessageVaultFacet.sol:318-321`)
- Impacted Asset: owner check result used by `isSolved` (`source/Challenge.sol:133-136`)
- Status: Unverified

### S-03 (Pattern 03: Forced control between entities)

Due to MessageVault trusting cross-entity digests derived from OpsTicket and FeeQuote state, attacker can control both entities and force MessageVault into executable envelope state via `bindEnvelopeRelay -> stageEnvelope -> sealEnvelopeWindow -> sealEnvelopeContext`.

- EntryPoint: `bindEnvelopeRelay(uint256,uint256,bytes32,bytes32)`
- Evidence: relay binding depends on `closedDigestByTicket`, `closeSealByTicket`, `threadStageByQuote`, `expiredDigestByQuote`, `expirySealByQuote` (`source/facets/MessageVaultFacet.sol:623-654`)
- Impacted Asset: execution gate to `only_sendMsg`
- Status: Unverified

### S-04 (Pattern 04: Control / Status conflict)

Due to balance-only postcondition check, attacker can preserve ETH balance while mutating sensitive storage through delegatecall, bypassing intended protection and impacting ownership/accounting state.

- EntryPoint: `only_sendMsg(bytes)`
- Evidence: invariant checks only `address(this).balance` equality (`source/facets/MessageVaultFacet.sol:308`, `source/facets/MessageVaultFacet.sol:322-324`)
- Impacted Asset: `contractOwner`, vault accounting variables (`source/Controller.sol:19`, `source/facets/MessageVaultFacet.sol:32-36`)
- Status: Unverified

### S-05 (Pattern 05: Trust boundary crossing)

Due to accepting attacker-controlled bytecode as trusted execution logic, attacker can inject behavior into trusted controller context via `only_sendMsg(bytes)` and impact privileged state.

- EntryPoint: `only_sendMsg(bytes)`
- Evidence: untrusted `_msg` transformed into contract code with `create` and executed by `delegatecall` (`source/facets/MessageVaultFacet.sol:309-321`)
- Impacted Asset: diamond storage and solve-critical ownership state
- Status: Unverified

## Quarantine

### Q-01 — Overloaded helper selector confusion

- Issue: there are overloaded fallback-style functions that always revert (`stageEnvelope(uint256,uint256,bytes32)`, `closeTicket(uint256)`, `commitQuoteThread(uint256,uint256,bytes32)`, `expireQuote(uint256)`), which could suggest alternate paths.
- Reason for quarantine: these selectors are not registered into controller in constructor cut list; only specific signatures are wired.
- Evidence: cut registration chooses 4-arg/2-arg variants only (`source/Challenge.sol:74`, `source/Challenge.sol:89`, `source/Challenge.sol:103`, `source/Challenge.sol:106`)
- Revisit if: selector table is modified later through `diamond_facet_cut`.
