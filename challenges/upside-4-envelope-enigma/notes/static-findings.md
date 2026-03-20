# Static Analysis Findings: upside-4-envelope-enigma

## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | `only_sendMsg(bytes)` | `MessageVaultFacet` | Attacker-controlled bytecode is `create`d then `delegatecall`ed in controller storage context (arbitrary storage mutation surface) | `source/facets/MessageVaultFacet.sol:311-321` | S-01, S-02, S-05 | Unverified |
| 2 | `bindEnvelopeRelay` -> `stageEnvelope` -> `sealEnvelopeWindow` -> `sealEnvelopeContext` | `MessageVaultFacet` | Execution gate to `only_sendMsg` is publicly reachable via deterministic digest checks from user-controlled ticket/quote state, not owner-gated | `source/facets/MessageVaultFacet.sol:156-281`, `602-729` | S-03 | Unverified |
| 3 | `only_sendMsg(bytes)` | `MessageVaultFacet` | Post-execution invariant enforces only ETH balance equality; does not assert owner/critical storage invariants | `source/facets/MessageVaultFacet.sol:308`, `322-324` | S-04 | Unverified |
| 4 | `get_facet_func_selectors`, `get_facets` | `DiamondLoupeFacet` | Unbounded `for` over `~uint32(0)` (view gas-DoS risk / impractical on-chain introspection) | `source/facets/DiamondLoupeFacet.sol:28-33`, `38-44`, `76-81`, `86-92` | Additional | Unverified |
| 5 | `register()` | `Challenge` | First-caller-wins challenger slot can be front-run/griefed before intended solver registers | `source/Challenge.sol:24-27`, `124-127` | Additional | Unverified |

## Entry Point List (Reviewed)

Note: controller-reachable facet selectors are fixed by constructor cut list in `source/Challenge.sol:41-115`.

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| `register()` | `Challenge` | `external` | no | one-time gate (`!initialized`) |
| `isSolved()` | `Challenge` | `external view` | no | none |
| `controllerAddress()` | `Challenge` | `external view` | no | none |
| `fallback()` | `Controller` | `external payable` | yes (`delegatecall` to facet) | selector must exist |
| `diamond_facet_cut(...)` | `DiamondCutFacet` | `external` | yes (`delegatecall` in init path) | owner-only |
| `owner()` | `OwnershipFacet` | `external view` | no | none |
| `transferOwnership(address)` | `OwnershipFacet` | `external` | no | owner-only |
| `deposit_eth_and_sendMsg(bytes)` | `MessageVaultFacet` | `external payable` | no | none |
| `withdraw_eth_and_sendMsg(uint256,bytes)` | `MessageVaultFacet` | `external` | yes (`call{value:}` to `msg.sender`) | sender balance check |
| `getContractBalance()` | `MessageVaultFacet` | `external view` | no | none |
| `only_sendMsg(bytes)` | `MessageVaultFacet` | `external` | yes (`create`, `delegatecall`) | envelope preconditions |
| `withdraw_all_eth_and_sendMsg(bytes)` | `MessageVaultFacet` | `external` | yes (`call{value:}` to `msg.sender`) | sender balance check |
| `deposit_eth_and_sendMsg_For(address,bytes)` | `MessageVaultFacet` | `external payable` | no | beneficiary != 0 |
| `setFee(uint256)` | `MessageVaultFacet` | `external` | no | owner-only |
| `getFee()` | `MessageVaultFacet` | `external view` | no | none |
| `balanceOf(address)` | `MessageVaultFacet` | `external view` | no | none |
| `totalSupply()` | `MessageVaultFacet` | `external view` | no | none |
| `bindEnvelopeRelay(...)` | `MessageVaultFacet` | `external` | no | ticket/quote/digest checks |
| `stageEnvelope(uint256,uint256,bytes32,bytes32)` | `MessageVaultFacet` | `external` | no | ticket/quote/digest checks |
| `sealEnvelopeWindow(bytes32)` | `MessageVaultFacet` | `external` | no | prepared stage required |
| `sealEnvelopeContext(bytes32)` | `MessageVaultFacet` | `external` | no | prepared + window required |
| `openTicket(bytes32,uint8)` | `OpsTicketFacet` | `external` | no | none |
| `acknowledgeTicket(uint256,bytes32)` | `OpsTicketFacet` | `external` | no | opener/state checks |
| `stageTicketClosure(uint256,bytes32)` | `OpsTicketFacet` | `external` | no | opener/state checks |
| `sealTicketClosure(uint256,bytes32)` | `OpsTicketFacet` | `external` | no | opener/state checks |
| `closeTicket(uint256,bytes32)` | `OpsTicketFacet` | `external` | no | opener/state checks |
| `ticketInfo(uint256)` | `OpsTicketFacet` | `external view` | no | none |
| `activeTicketOf(address)` | `OpsTicketFacet` | `external view` | no | none |
| `opsScoreOf(address)` | `OpsTicketFacet` | `external view` | no | none |
| `requestQuote(uint128,uint16)` | `FeeQuoteFacet` | `external` | no | basic input checks |
| `quotePreview(uint128,uint16)` | `FeeQuoteFacet` | `external pure` | no | none |
| `lockQuote(uint256,uint64)` | `FeeQuoteFacet` | `external` | no | requester/state checks |
| `commitQuoteThread(uint256,uint256,bytes32,bytes32)` | `FeeQuoteFacet` | `external` | no | requester + closed ticket + digest checks |
| `stageQuoteExpiry(uint256,bytes32)` | `FeeQuoteFacet` | `external` | no | requester + thread committed |
| `sealQuoteExpiry(uint256,bytes32)` | `FeeQuoteFacet` | `external` | no | requester + expiry staged |
| `expireQuote(uint256,bytes32)` | `FeeQuoteFacet` | `external` | no | requester + seal checks |
| `quoteInfo(uint256)` | `FeeQuoteFacet` | `external view` | no | none |
| `latestQuoteOf(address)` | `FeeQuoteFacet` | `external view` | no | none |
| `quotePointsOf(address)` | `FeeQuoteFacet` | `external view` | no | none |
| `threadStageOf(uint256)` | `FeeQuoteFacet` | `external view` | no | none |
| `get_facets()` | `DiamondLoupeFacet` | `external view` | no | none |
| `get_facet_func_selectors(address)` | `DiamondLoupeFacet` | `external view` | no | none |
| `facetAddresses()` | `DiamondLoupeFacet` | `external view` | no | none |
| `getFacetAddress(bytes4)` | `DiamondLoupeFacet` | `external view` | no | none |
| `supportsInterface(bytes4)` | `DiamondLoupeFacet` | `external view` | no | none |

## Unmapped Public/External Functions (Reviewed)

These functions exist in source but are not wired in the constructor cut list, so they are not reachable through `Controller` fallback under initial deployment.

| Function | Contract | Reason Not Reachable | Evidence |
|----------|----------|----------------------|----------|
| `stageEnvelope(uint256,uint256,bytes32)` | `MessageVaultFacet` | 3-arg selector not added; 4-arg selector added instead | `source/Challenge.sol:74`, `source/facets/MessageVaultFacet.sol:227-229` |
| `closeTicket(uint256)` | `OpsTicketFacet` | 1-arg selector not added; 2-arg selector added instead | `source/Challenge.sol:89`, `source/facets/OpsTicketFacet.sol:208-210` |
| `commitQuoteThread(uint256,uint256,bytes32)` | `FeeQuoteFacet` | 3-arg selector not added; 4-arg selector added instead | `source/Challenge.sol:103`, `source/facets/FeeQuoteFacet.sol:198-204` |
| `expireQuote(uint256)` | `FeeQuoteFacet` | 1-arg selector not added; 2-arg selector added instead | `source/Challenge.sol:106`, `source/facets/FeeQuoteFacet.sol:457-459` |
| `expiryStageOf(uint256)` | `FeeQuoteFacet` | selector omitted from quote selector list | `source/Challenge.sol:99-110`, `source/facets/FeeQuoteFacet.sol:496-498` |
| `validateMessage(bytes)` | `MessageVaultFacet` | public in facet source, but selector not explicitly registered | `source/facets/MessageVaultFacet.sol:414-427`, `source/Challenge.sol:62-77` |
| `_decode_data_owner(bytes,uint256)` | `MessageVaultFacet` | public in facet source, but selector not explicitly registered | `source/facets/MessageVaultFacet.sol:429-437`, `source/Challenge.sol:62-77` |
| `_data_sym_validation(bytes,uint256)` | `MessageVaultFacet` | public in facet source, but selector not explicitly registered | `source/facets/MessageVaultFacet.sol:439-446`, `source/Challenge.sol:62-77` |

## Vulnerability Class Checklist

| Class | Assessment | Evidence |
|-------|------------|----------|
| Access Control | Present risk on indirect path (`delegatecall`); direct privileged functions are owner-gated | `source/facets/OwnershipFacet.sol:28-33`, `source/facets/DiamondCutFacet.sol:46-47`, `source/facets/MessageVaultFacet.sol:370-379`, `311-321` |
| Reentrancy | Guard present on withdraw/execute paths; CEI mostly respected | `source/facets/MessageVaultFacet.sol:130-147`, `286-330`, `731-740` |
| Arithmetic | No unchecked math found; Solidity 0.8 checked arithmetic | pragma + arithmetic in facets |
| Oracle / Price | Absent | no oracle/AMM usage |
| Signature / Permit | Absent | no ECDSA/permit logic |
| Flash Loan | Absent | no pool/lending assumptions |
| Delegatecall / Proxy | Present and high-impact | proxy fallback + payload delegatecall (`source/Controller.sol:53-77`, `source/facets/MessageVaultFacet.sol:311-321`) |
| ERC20 / Token quirks | Absent | native ETH accounting only |
| Storage | Shared-slot design intentional (diamond); mutation risk if arbitrary delegatecall reached | `source/Controller.sol:8`, `source/facets/*` shared slot constants |
| Randomness / Ordering | Timestamp used for bookkeeping only; no randomness security | `source/facets/OpsTicketFacet.sol:65`, `88`; `source/facets/FeeQuoteFacet.sol:105`, `134` |
| Trust Assumptions | Present: untrusted bytecode and cross-facet digest trust | `source/facets/MessageVaultFacet.sol:311-321`, `623-654` |

## End-to-End Path Traces

### S-01: Untrusted payload execution -> owner-impact path

1. Attacker registers as challenger (`register`) to satisfy `isSolved` participant requirement.
   - Evidence: `source/Challenge.sol:124-127`, `131-136`.
2. Attacker can progress ticket + quote + envelope states under their own address.
   - Evidence: opener/requester checks are `msg.sender`-bound, not privileged (`source/facets/OpsTicketFacet.sol:84-105`, `source/facets/FeeQuoteFacet.sol:129-154`, `source/facets/MessageVaultFacet.sol:184-191`).
3. After `sealEnvelopeContext`, attacker calls `only_sendMsg(bytes)`.
   - Evidence: required staged/window/dispatch checks (`source/facets/MessageVaultFacet.sol:289-307`).
4. Function deploys attacker bytes and delegatecalls in controller context.
   - Evidence: `source/facets/MessageVaultFacet.sol:311-321`.

Asset impact: potential `contractOwner` overwrite and downstream control of owner-gated paths.

Static result: path is code-reachable; exploit payload feasibility remains **Unverified**.

### S-02: Privilege separation violation (non-owner -> owner-equivalent effect)

1. Direct owner functions reject attacker by default.
   - Evidence: `MustBeContractOwner` in `transferOwnership` / `diamond_facet_cut` / `setFee` checks (`source/facets/OwnershipFacet.sol:32`, `source/facets/DiamondCutFacet.sol:46`, `source/facets/MessageVaultFacet.sol:371`).
2. Indirect path exists via `only_sendMsg` delegatecall context.
   - Evidence: same execution context mutation surface (`source/facets/MessageVaultFacet.sol:318-321`).

Break point if attempted directly: owner check revert.

Static result: direct path blocked; indirect privilege-equivalent path candidate exists. **Unverified**.

### S-03: Forced control between entities (Ops/Quote -> MessageVault)

1. Attacker opens/closes own ticket.
   - Evidence: `openTicket`/`acknowledgeTicket`/`stageTicketClosure`/`sealTicketClosure`/`closeTicket` (`source/facets/OpsTicketFacet.sol:52-206`).
2. Attacker requests/locks/threads/expires own quote.
   - Evidence: quote lifecycle (`source/facets/FeeQuoteFacet.sol:91-455`).
3. `bindEnvelopeRelay` checks and derives relay from those states.
   - Evidence: `_validateEnvelopeRelayBinding` requires thread/closed/sealed/expired digests (`source/facets/MessageVaultFacet.sol:630-654`).

Asset impact: gates are satisfiable by same actor; transition to executable envelope appears reachable.

Static result: no privileged actor needed in this chain. **Unverified**.

### S-04: Control/Status conflict (balance-only invariant)

1. `only_sendMsg` snapshots ETH balance before delegatecall.
   - Evidence: `source/facets/MessageVaultFacet.sol:308`.
2. After delegatecall, only `address(this).balance` equality is asserted.
   - Evidence: `source/facets/MessageVaultFacet.sol:322-324`.
3. No explicit invariant on owner slot / selector map / vault mappings after execution.

Asset impact: storage can change while ETH balance stays constant.

Static result: invariant scope appears narrow and bypassable for non-balance assets. **Unverified**.

### S-05: Trust boundary crossing via user bytecode

1. `_msg` is attacker input with minimal shape checks (`length`, embedded owner, symbol marker).
   - Evidence: `source/facets/MessageVaultFacet.sol:414-445`.
2. Same bytes are used as init code for `create` and then executed via `delegatecall`.
   - Evidence: `source/facets/MessageVaultFacet.sol:309-321`.

Asset impact: trusted controller context consumes untrusted behavior.

Static result: trust boundary crossing is explicit in code. **Unverified**.

## Dead Ends

### D-01: Direct call to privileged functions for immediate takeover

- Attempted path: `transferOwnership`, `diamond_facet_cut`, `setFee` as non-owner.
- Block reason: strict owner checks (`MustBeContractOwner`).
- Evidence: `source/facets/OwnershipFacet.sol:32`, `source/facets/DiamondCutFacet.sol:46`, `source/facets/MessageVaultFacet.sol:370-371`.

### D-02: Shortcut through overloaded fallback helper signatures

- Attempted path: `stageEnvelope(uint256,uint256,bytes32)`, `closeTicket(uint256)`, `commitQuoteThread(uint256,uint256,bytes32)`, `expireQuote(uint256)`.
- Block reason: these selectors are not added in constructor cut list; reachable variants are different signatures.
- Evidence: registered selectors (`source/Challenge.sol:74`, `89`, `103`, `106`) vs reverting overloads (`source/facets/MessageVaultFacet.sol:227-229`, `source/facets/OpsTicketFacet.sol:208-210`, `source/facets/FeeQuoteFacet.sol:198-204`, `457-459`).

### D-03: `isSolved` without registration

- Attempted path: satisfy owner/balance only.
- Block reason: hard require on `challenger != address(0)`.
- Evidence: `source/Challenge.sol:132`.
