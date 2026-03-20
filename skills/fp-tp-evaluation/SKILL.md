# SKILL.md — FP / TP Evaluation

## When to Use This Skill

Activate this skill in Phase 3, after both static and dynamic analysis are complete.
Use it whenever you need to:
- Classify every vulnerability candidate as TP, FP, or Inconclusive
- Document the specific evidence that supports each classification
- Filter out false positives before investing effort in exploit development
- Decide whether to chain multiple TPs or pursue a single TP exploit

Do NOT discard FP candidates without recording why they are false positives.
Do NOT proceed to Phase 4 with unclassified candidates.

---

## Prerequisites

Before starting, read:
- `notes/threat-model-scenarios.md` — full scenario list
- `notes/static-findings.md` — code-level evidence
- `notes/dynamic-test-runs.md` — test results for each candidate

---

## Classification Definitions

### TP (True Positive)
A vulnerability that is:
1. Present in the source code (static evidence exists)
2. Actually triggerable at runtime (dynamic test passed OR logical proof is airtight)
3. Reachable via a named EntryPoint
4. Leads to a state that satisfies or contributes to `isSolved()`

### FP (False Positive)
A vulnerability that appears problematic in source but is NOT exploitable because:
- A check correctly prevents exploitation (and the check cannot be bypassed)
- The entry point is unreachable from the attacker's context
- The required precondition cannot be satisfied
- The impact does not reach `isSolved()`

### Inconclusive
A candidate where:
- Static evidence exists but dynamic testing was not conclusive
- The path is theoretically possible but depends on conditions not yet verified
- Further investigation is needed before classification

---

## Step 1: Build the Classification Table

For every scenario from `notes/threat-model-scenarios.md`, create a row:

```markdown
| # | Scenario ID | Description | Classification | Primary Evidence | Notes |
|---|-------------|-------------|----------------|-----------------|-------|
| 1 | S-01 | Reentrancy in withdraw() | TP | testExploit_v2 PASS | Drains vault completely |
| 2 | S-02 | Oracle price manipulation | FP | Oracle uses TWAP (Oracle.sol:L44) | Spot price not used |
| 3 | S-03 | Uninitialized owner | TP | testExploit_v3 PASS | Combined with S-01 |
| 4 | S-04 | Permit replay | Inconclusive | No test yet | Need to find signed permit |
```

---

## Step 2: TP Confirmation Checklist

For each TP candidate, verify all of the following:

- [ ] **Entry point exists and is callable by attacker**
  (not gated by a check the attacker cannot satisfy)
- [ ] **Dynamic test passed** OR logical proof is complete and airtight
- [ ] **Impact is concrete**: describe exactly what state changes
- [ ] **Impact reaches `isSolved()`**: trace from the exploit to the solved condition
- [ ] **No blocking condition remains**: no require/modifier left unaddressed

If any item is not checked, the candidate is Inconclusive, not TP.

---

## Step 3: FP Evidence Standard

An FP classification requires one of these concrete blocking reasons:

| Blocking Reason | Example Evidence |
|----------------|-----------------|
| Access control check | `require(msg.sender == owner)` at Vault.sol:L55 — attacker cannot be owner |
| Reentrancy guard | `nonReentrant` modifier at Vault.sol:L44 — re-entry reverts |
| Arithmetic protection | `unchecked` block only used after bounds verification — no overflow possible |
| View function | `getPrice()` is `view` — cannot change state |
| Precondition impossible | Requires token balance > total supply — cannot satisfy |
| Already fixed | Check added in a later function call in the same tx |

Write out the FP reason in full — "seems safe" is not acceptable evidence.

---

## Step 4: Inconclusive Handling

For each Inconclusive candidate:
1. State the specific question that needs answering
2. Specify the next investigation step
3. Set a priority (High / Medium / Low)

```markdown
### S-04 — Permit Replay (Inconclusive)

Blocking question: Does a signed permit exist in the challenge setup that can be replayed?
Next step: Check challenge constructor or setup transaction for a permit call
Priority: Medium — if a signed permit exists, this is an easy TP
```

Inconclusive candidates should be revisited before Phase 4 if time allows.

---

## Step 5: TP Prioritization and Chaining Decision

After classifying all candidates, decide on the exploit strategy:

### Single TP exploit
If one TP is sufficient to satisfy `isSolved()` on its own:
- Proceed directly to Skill 6 with that TP
- Note why chaining is not necessary

### Chained TP exploit
If `isSolved()` requires multiple conditions, or if chaining increases reliability:
- List the chain order with justification
- Note dependencies between TPs (e.g., S-03 must execute before S-01)

```markdown
## Exploit Strategy Decision

### Option A: Single exploit via S-01
S-01 alone drains the vault completely → isSolved() returns true.
Impact: sufficient.
Complexity: low.
Decision: Use Option A.

### Option B: Chain S-03 → S-01
S-03 (takeover owner) → S-01 (drain via privileged withdraw)
More reliable but adds one tx.
Decision: Not needed — Option A is sufficient.
```

---

## Step 6: Write `notes/fp-tp-triage.md`

```markdown
# FP / TP Triage: {challenge-id}

## Classification Table

| # | Scenario | Classification | Evidence | Notes |
|---|----------|----------------|----------|-------|
| 1 | S-01: reentrancy withdraw() | TP | testExploit_v2 PASS | Drains 1 ETH |
| 2 | S-02: oracle spot price | FP | Oracle.sol:L44 TWAP used | Not manipulable |
| 3 | S-03: uninitialized owner | TP | testExploit_v3 PASS | Prerequisite for chain |
| 4 | S-04: permit replay | Inconclusive | No permit found yet | Low priority |

## TP Details

### S-01 — Reentrancy in withdraw()
**Entry point**: Vault.withdraw(uint256)
**Path**: attacker.receive() → Vault.withdraw() → loop
**Impact**: Vault ETH balance = 0
**isSolved() condition met**: yes — Challenge.sol:L22
**Test**: poc/test/Solve.t.sol::testExploit_v2 → PASS

### S-03 — Uninitialized owner
**Entry point**: Vault.initialize(address)
**Path**: attacker calls initialize() before deployer
**Impact**: attacker becomes owner
**isSolved() condition met**: enables S-01 chain, but S-01 standalone is sufficient
**Test**: poc/test/Solve.t.sol::testExploit_v3 → PASS

## FP Details

### S-02 — Oracle spot price manipulation
**Blocking reason**: Oracle.sol uses TWAP with 30-minute window (Oracle.sol:L44)
**Confirmation**: flash loan cannot move TWAP within one block
**Status**: FP — discard

## Inconclusive

### S-04 — Permit replay
...

## Exploit Strategy

**Selected path**: S-01 standalone
**Justification**: Single TX, sufficient impact, test confirmed
**Proceed to**: Skill 6 with S-01
```

---

## Output Files

| File | Content |
|------|---------|
| `notes/fp-tp-triage.md` | Full classification table, TP details, FP evidence, exploit strategy |

---

## Quality Checks Before Finishing

- [ ] Every scenario from the threat model appears in the table
- [ ] Every TP has a passing test OR an airtight logical proof
- [ ] Every FP has a specific blocking code reference (file:line)
- [ ] No candidates are silently dropped — all appear in TP, FP, or Inconclusive
- [ ] Exploit strategy decision is documented with justification
- [ ] Inconclusive items have a next investigation step defined