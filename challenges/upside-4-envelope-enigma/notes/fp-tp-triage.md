# FP / TP Triage: upside-4-envelope-enigma

## Classification Table

| # | Candidate (from static-findings) | Classification | Primary Evidence | Notes |
|---|----------------------------------|----------------|------------------|-------|
| 1 | C-01: `only_sendMsg(bytes)` delegatecall execution surface | TP | `source/facets/MessageVaultFacet.sol:311-321` | Untrusted bytecode executes in controller storage context via reachable entrypoint chain |
| 2 | C-02: Publicly reachable envelope gate chain (`bindEnvelopeRelay -> ... -> sealEnvelopeContext`) | TP | `source/facets/MessageVaultFacet.sol:156-281`, `602-729`; `source/facets/OpsTicketFacet.sol:52-206`; `source/facets/FeeQuoteFacet.sol:91-455` | Preconditions are attacker-drivable and deterministic (no owner/signature secret gate) |
| 3 | C-03: `only_sendMsg` post-check validates only ETH balance | TP | `source/facets/MessageVaultFacet.sol:308`, `322-324` | Storage integrity (owner/selector/vault mappings) is not post-asserted |
| 4 | C-04: DiamondLoupe unbounded selector scans | FP | `source/facets/DiamondLoupeFacet.sol:28-33`, `76-81`; `source/Challenge.sol:131-136` | Gas-heavy view risk exists, but no path from this issue to owner takeover or solver balance condition |
| 5 | C-05: `register()` first-caller-wins race | FP | `source/Challenge.sol:124-127`, `131-136` | This is enrollment semantics; it does not by itself create unauthorized control over controller assets/state |

## TP Details

### C-01 — `only_sendMsg(bytes)` delegatecall surface

- Entry point: `MessageVaultFacet.only_sendMsg(bytes)`
- Static path:
  1. User input `_msg` is treated as contract init code (`create`).
  2. Created contract is immediately `delegatecall`ed with empty calldata.
  3. Execution context is controller storage due diamond delegate dispatch model.
- Evidence:
  - `create` + `delegatecall`: `source/facets/MessageVaultFacet.sol:311-321`
  - controller fallback delegate-dispatch: `source/Controller.sol:53-77`
- Concrete impact:
  - Runtime code can mutate storage slots used by owner/selector/vault state.
- `isSolved()` linkage:
  - `isSolved` requires `owner == challenger` (`source/Challenge.sol:133-136`); storage-context mutation contributes directly to this condition.
- Remaining blocking condition:
  - Must first satisfy envelope gate chain (resolved by C-02 as statically reachable).

### C-02 — Envelope gate chain is attacker-reachable

- Entry points:
  - `openTicket`, `acknowledgeTicket`, `stageTicketClosure`, `sealTicketClosure`, `closeTicket`
  - `requestQuote`, `lockQuote`, `commitQuoteThread`, `stageQuoteExpiry`, `sealQuoteExpiry`, `expireQuote`
  - `bindEnvelopeRelay`, `stageEnvelope`, `sealEnvelopeWindow`, `sealEnvelopeContext`
- Static proof outline:
  1. Ticket/quote ownership checks bind to caller itself (`msg.sender`), not privileged owner role.
  2. Digest checks are deterministic hashes of on-chain state values attacker can produce by prior steps.
  3. No signer, oracle, or secret material is required to satisfy the chain.
- Evidence:
  - Ticket lifecycle checks: `source/facets/OpsTicketFacet.sol:84-206`
  - Quote lifecycle checks: `source/facets/FeeQuoteFacet.sol:129-455`
  - Relay/dispatch digest requirements: `source/facets/MessageVaultFacet.sol:156-281`, `630-729`
- `isSolved()` linkage:
  - This chain is the required reachability path to C-01 execution, which can alter solve-relevant state.
- Remaining blocking condition:
  - None identified in static logic beyond correct digest construction.

### C-03 — Balance-only postcondition (storage integrity gap)

- Entry point: `MessageVaultFacet.only_sendMsg(bytes)`
- Static proof:
  - Before execution, only ETH balance snapshot is taken (`balanceBefore`).
  - After delegatecall, only `address(this).balance` equality is checked.
  - No assertion validates owner slot, selector map, or vault mappings.
- Evidence: `source/facets/MessageVaultFacet.sol:308`, `322-324`
- Concrete impact:
  - Any payload that preserves ETH balance can still mutate privileged storage.
- `isSolved()` linkage:
  - Ownership/state mutation can satisfy or assist `owner == challenger` precondition (`source/Challenge.sol:133-136`).

## FP Details

### C-04 — DiamondLoupe unbounded scans

- Blocking reason (for challenge exploit objective):
  - Even if view calls are impractical on-chain, this does not grant control over `contractOwner` nor raise challenger EOA balance.
- Evidence:
  - Heavy loops: `source/facets/DiamondLoupeFacet.sol:28-33`, `76-81`
  - Solve condition depends on owner + challenger balance: `source/Challenge.sol:133-136`
- Classification: FP (solve-irrelevant for this challenge).

### C-05 — First-caller registration race

- Blocking reason (for vulnerability exploitation semantics):
  - `register` sets solver identity once, but does not itself bypass any owner/balance control or create unauthorized state write primitive.
- Evidence:
  - One-time registration: `source/Challenge.sol:124-127`
  - Remaining hard conditions still required: `source/Challenge.sol:133-136`
- Classification: FP (grief/race characteristic, not exploit primitive by itself).

## Inconclusive

No candidate remains unclassified under current static-only scope.

## Exploit Strategy Decision (Static-Only)

- Selected chain: **C-02 -> C-01 (+ C-03 condition gap as enabler)**
- Rationale:
  1. C-02 provides attacker-controlled path to execution gate.
  2. C-01 provides privileged storage mutation surface.
  3. C-03 explains why post-checks do not block non-balance storage mutation.
- Note:
  - Dynamic validation is still required in next phase to confirm concrete end-state construction for full `isSolved` satisfaction.
