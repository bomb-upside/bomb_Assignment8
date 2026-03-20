# SKILL.md — Threat Modeling & Scenario Analysis

## When to Use This Skill

Activate this skill at the start of every challenge (Phase 1).
Use it whenever you need to:
- Map the attack surface of a smart contract system
- Classify contracts, actors, and assets into a structured model
- Generate adversarial scenarios that drive later analysis phases
- Determine which entry points are worth investigating

Do NOT use this skill for writing exploit code or running tests.

---

## Overview

This skill applies a **6-axis classification system** to build a codebase-grounded object graph,
then uses that graph as a substrate to generate **deterministic narrative threat scenarios**.

The output feeds directly into Skill 2 (static analysis) and Skill 5 (FP/TP evaluation).

---

## Step 1: Read Source Files in Order

Always read files in this order to build context progressively:

1. `Challenge.sol` / `Level.sol` / `IChallenge.sol`
   - Find `isSolved()` — this is your attack goal
   - Note any setup functions, constructor parameters, initial balances

2. Main contract (largest or most central .sol file)
   - Identify all external/public functions
   - Note state variables and their types
   - Identify ownership, roles, or access control patterns

3. Interfaces (IXxx.sol files)
   - Identify callback hooks the attacker can implement
   - Note any functions the attacker is expected to call

4. Harness / Setup contracts
   - Understand how the challenge is initialized on-chain
   - Note what assets are pre-deployed and with what balances

5. Supporting contracts (Oracle, Factory, Token, Router, etc.)
   - Map dependencies and trust relationships
   - Note any contracts the main contract calls externally

6. `README.md`, `config.yaml`, `verifier.py`
   - Confirm deployment parameters
   - Understand flag verification mechanism

---

## Step 2: 6-Axis Classification

For each axis, extract entries grounded in actual code evidence.
Every entry must cite a specific file and line range.

### Actor
Who can interact with the system?
- External EOA (the attacker's address)
- Contract deployer / owner
- Other privileged roles (admin, operator, keeper, etc.)
- Callback implementors (contracts that implement interfaces)

Format:
```
- Actor: Attacker (EOA)
  Privilege: none by default
  Evidence: any address can call Challenge.sol:setup()
```

### Entity
What are the logical components and boundaries?
- Each deployed contract is an entity
- Note trust boundaries between contracts (e.g., only owner can call X)

Format:
```
- Entity: PriceOracle
  Role: provides price data to MainVault
  Boundary: callable by anyone (no access control on getPrice())
  Evidence: Oracle.sol:L34 — no msg.sender check
```

### Asset
What is worth protecting or stealing?
- ETH or token balances in contracts
- Privileged state (owner address, paused flag, whitelist)
- The `isSolved()` condition itself

Format:
```
- Asset: ETH balance in MainVault (initial: 1 ETH)
  Impact if stolen: isSolved() returns true
  Evidence: Challenge.sol:L22 — isSolved checks address(vault).balance == 0
```

### Flow
How does data and control move through the system?
- Trace each public entry point to the assets it can affect
- Note callback chains (A calls B which calls C)

Format:
```
- Flow: deposit() → internal _credit() → balances[user] += amount
  External call: none
  Asset affected: balances mapping
```

### Status
What preconditions and state transitions exist?
- Constructor / initialization state
- Lifecycle flags (initialized, paused, settled, etc.)
- Time-based conditions (block.timestamp, deadline)

Format:
```
- Status: initialized = false before setup() is called
  Risk: setup() can be called by anyone
  Evidence: Challenge.sol:L18 — no initializer guard
```

### Control
What protections exist?
- `onlyOwner`, `onlyRole`, custom modifiers
- `require` and `revert` conditions
- Reentrancy guards (`nonReentrant`, manual locks)
- Signature or permit checks

Format:
```
- Control: withdraw() requires msg.sender == owner
  Weakness: owner is set in constructor but never validated as non-zero
  Evidence: Vault.sol:L55
```

---

## Step 3: Threat Model Document

Write `notes/threat-model-scenarios.md` with this structure:

```markdown
## 6-Axis Classification

### Actor
...

### Entity
...

### Asset
...

### Flow
...

### Status
...

### Control
...

## Attack Surface Summary

List all public/external entry points with brief notes:
| Function | Contract | Access | Notes |
|----------|----------|--------|-------|
| ...      | ...      | public | ...   |

## Scenario Candidates
...
```

---

## Step 4: Generate Scenarios

Use the 5 core patterns to generate scenario candidates.
**Every scenario must have an EntryPoint. Scenarios without one go to Quarantine.**

### Pattern 01 — Actor → Entity → Asset
Can an actor reach an asset via an entry point?
```
Due to [control weakness in Entity],
[Actor] can call [EntryPoint]
and impact [Asset].
```

### Pattern 02 — Actor Privilege Separation Violation
Can a low-privilege actor gain a high-privilege actor's capabilities?
```
Due to [missing access check on Function],
[unprivileged Actor] can perform actions
reserved for [privileged Actor]
and impact [Asset].
```

### Pattern 03 — Forced Control Between Entities
Can one entity manipulate another to reach an asset?
```
Due to [Entity1 trusting Entity2's return value without validation],
[Attacker] can manipulate [Entity2]
to cause [Entity1] to impact [Asset].
```

### Pattern 04 — Control / Status Conflict
Can a control or status condition be bypassed or manipulated?
```
Due to [Control check being bypassable via Status manipulation],
[Actor] can reach [Asset]
despite the intended protection.
```

### Pattern 05 — Trust Boundary Crossing
Can untrusted data or caller enter a trust zone?
```
Due to [Entity accepting untrusted input/callback],
[Attacker-controlled contract] can inject behavior
into [trusted Entity]
and impact [Asset].
```

---

## Step 5: Quarantine

Scenarios that cannot be assigned an EntryPoint must be logged separately:

```markdown
## Quarantine

### Q-01 — [Short description]
Issue: [What the theoretical problem is]
Reason for quarantine: No reachable EntryPoint found in source
Revisit if: [Condition under which this might become viable]
```

---

## Output Files

| File | Content |
|------|---------|
| `notes/initial-observations.md` | File structure, contract roles, success condition, initial guesses |
| `notes/threat-model-scenarios.md` | Full 6-axis model + all scenario candidates + quarantine list |

---

## Quality Checks Before Finishing

- [ ] Every classification entry has a file + line citation
- [ ] Every scenario has a named EntryPoint
- [ ] All public/external functions are covered in the attack surface table
- [ ] Scenarios without EntryPoints are in Quarantine, not discarded
- [ ] `isSolved()` condition is clearly stated
- [ ] At least one scenario from each of the 5 patterns was attempted