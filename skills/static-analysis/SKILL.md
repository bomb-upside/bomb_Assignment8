# SKILL.md — Static Analysis

## When to Use This Skill

Activate this skill in Phase 2a, after Skill 1 has produced `notes/threat-model-scenarios.md`.
Use it whenever you need to:
- Confirm vulnerability candidates at the source code level
- Trace end-to-end execution paths from entry point to asset
- Gather concrete code evidence for each threat scenario
- Identify additional vulnerabilities not captured in the threat model

Do NOT use this skill to write exploit code or run tests.
Do NOT modify files in `source/` — read only.

---

## Prerequisites

Before starting, read:
- `notes/threat-model-scenarios.md` — for the scenario list and entry points
- All files in `source/` — for the full codebase

---

## Step 1: Map Every Entry Point

For each public/external function in every contract, record:

```
Function: withdraw(uint256 amount)
Contract: Vault.sol
Visibility: external
Modifiers: none
Calls out: token.transfer(msg.sender, amount)  ← external call
State changes: balances[msg.sender] -= amount
Order: state change AFTER external call  ← reentrancy risk
```

Pay special attention to:
- Functions that change state AND make external calls
- Functions that accept arbitrary `address` parameters
- Functions that rely on `msg.sender` for authorization
- Functions that interact with tokens (transfer, transferFrom, safeTransfer)
- Functions with `delegatecall` or `call{value:}(...)`

---

## Step 2: Vulnerability Class Checklist

Work through each class systematically. For each item, note: present / absent / unclear.

### Access Control
- [ ] Is there an `onlyOwner` or role check on every privileged function?
- [ ] Is ownership initialized correctly (non-zero, not settable by anyone)?
- [ ] Can `tx.origin` be used instead of `msg.sender` to bypass checks?
- [ ] Are there initialization functions callable by anyone?
- [ ] Can a proxy's implementation slot be taken over?

### Reentrancy
- [ ] Does any function make an external call before updating state?
- [ ] Is `nonReentrant` or a manual lock applied where needed?
- [ ] Are there read-only reentrancy opportunities?
  (view functions used in other protocols that can be manipulated mid-call)
- [ ] Does a token's `transfer` or hook (ERC777, ERC1155) trigger a callback?

### Arithmetic
- [ ] Are there unchecked blocks? If so, are overflows/underflows possible?
- [ ] Are there division operations that could truncate to zero?
- [ ] Are share-based calculations using the correct rounding direction?
  (round in favor of the protocol, not the user)
- [ ] Can a first-depositor inflate share price?

### Oracle / Price Manipulation
- [ ] Is any price, rate, or balance read from a spot source (AMM, balanceOf)?
- [ ] Can an attacker use a flash loan to manipulate that source?
- [ ] Is a TWAP or external oracle used instead?
- [ ] Is the oracle return value validated (non-zero, non-stale)?

### Signature / Permit
- [ ] Are signatures validated with `ecrecover`?
- [ ] Is there replay protection (nonce, chainId, deadline)?
- [ ] Can a signature be used across different contracts or chains?
- [ ] Is the zero address (`address(0)`) returned by failed `ecrecover` handled?

### Flash Loan
- [ ] Can a flash loan change the state an attacker needs?
- [ ] Are any checks performed before the loan is repaid?
- [ ] Does the contract assume balances are "real" without verification?

### Delegatecall / Proxy
- [ ] Does a proxy's storage layout match the implementation's?
- [ ] Can the implementation contract be self-destructed?
- [ ] Is the initializer protected from being called twice?
- [ ] Can an attacker call `initialize()` on the implementation directly?

### ERC20 / Token Quirks
- [ ] Does the contract handle fee-on-transfer tokens correctly?
- [ ] Does the contract handle rebasing tokens correctly?
- [ ] Is `approve` used with a non-zero allowance (double-spend risk)?
- [ ] Is `transferFrom` return value checked?

### Storage
- [ ] Are there storage collisions in upgradeable contracts?
- [ ] Are any storage variables accidentally shadowed in a derived contract?
- [ ] Are uninitialized storage pointers present?

### Randomness / Ordering
- [ ] Is `block.timestamp`, `block.number`, or `blockhash` used for randomness?
- [ ] Can a miner or sequencer manipulate the outcome?
- [ ] Is there a front-running opportunity on any state-changing transaction?

### Trust Assumptions
- [ ] Does the contract call an external address it received as a parameter?
- [ ] Does the contract trust return values from user-supplied contracts?
- [ ] Is there a callback to `msg.sender` or an arbitrary address?

---

## Step 3: End-to-End Path Tracing

For each scenario from `notes/threat-model-scenarios.md`, trace the full execution path:

```
Scenario: S-01 reentrancy in withdraw()

Path:
1. Attacker deploys MaliciousContract implementing receive()
2. Attacker calls Vault.deposit{value: 1 ether}()
   → balances[attacker] = 1 ether
3. Attacker calls Vault.withdraw(1 ether)
   → check: balances[attacker] >= 1 ether  ✓
   → external call: attacker.call{value: 1 ether}()
      → receive() triggers → calls Vault.withdraw(1 ether) again
         → check: balances[attacker] still == 1 ether  ✓  (not updated yet)
         → external call: attacker.call{value: 1 ether}()  ← drained again
   → balances[attacker] = 0  ← too late

Asset impact: Vault ETH balance drained → isSolved() returns true
Evidence: Vault.sol:L88 — transfer before balance update
```

If a path cannot be completed (blocked by a check), note exactly where it breaks.

---

## Step 4: Write `notes/static-findings.md`

```markdown
## Candidate Vulnerabilities

| # | Function | Contract | Issue | Evidence (file:line) | Scenario | Status |
|---|----------|----------|-------|----------------------|----------|--------|
| 1 | withdraw() | Vault.sol | External call before state update | Vault.sol:L88 | S-01 | Unverified |
| 2 | getPrice() | Oracle.sol | Spot price from AMM balanceOf | Oracle.sol:L34 | S-03 | Unverified |

## Entry Point List

| Function | Contract | Visibility | External Calls | Access Control |
|----------|----------|------------|----------------|----------------|
| ...      | ...      | external   | yes / no       | none / onlyOwner |

## End-to-End Path Traces

### S-01: [scenario title]
[Full path trace as shown above]

### S-02: [scenario title]
...

## Dead Ends

### [Function] — not exploitable
Reason: [specific check or property that blocks it]
Evidence: [file:line]
```

---

## Step 5: MCP Usage (Skill 4 — optional)

If available, use MCP tools for:
- Fetching on-chain bytecode to verify deployed logic matches source
- Querying historical transactions to understand how a contract has been used
- Checking token balances or storage slots on the target chain

Activate Skill 4 only when static source analysis is insufficient.

---

## Output Files

| File | Content |
|------|---------|
| `notes/static-findings.md` | Vulnerability table, entry point list, path traces, dead ends |

---

## Quality Checks Before Finishing

- [ ] Every entry in the vulnerability table has a file:line citation
- [ ] Every scenario from the threat model has been attempted (even if result is dead end)
- [ ] All public/external functions have been reviewed
- [ ] Dead ends are documented with specific blocking evidence
- [ ] No assumption is made without code evidence
- [ ] `isSolved()` condition is reachable from at least one traced path