# SKILL.md — Solutions Report Generation

## When to Use This Skill

Activate this skill after Phase 4 is complete and the flag has been captured.
Use it to generate the final `solutions.md` report.

Do NOT activate this skill before flag capture — the report requires complete evidence.

---

## Prerequisites

Before starting, verify the following files exist:

- `notes/initial-observations.md`
- `notes/threat-model-scenarios.md`
- `notes/static-findings.md`
- `notes/fp-tp-triage.md`
- `poc/test/Solve.t.sol`
- `poc/script/Solve.s.sol`
- `evidence/tx/broadcast-output.txt`
- `evidence/logs/flag-response.json`

---

## Output Language & Tone

- **Output language**: Korean (all prose, section headings, explanations)
- **Code, function names, variable names**: English as-is, never translated
- **Tone**: Conversational — write as if explaining to someone learning smart contract security for the first time
- **Use analogies**: Introduce a real-world analogy before using technical terminology

---

## Report Structure

Write `report/solutions.md` following this exact structure.
All section headings and body text must be written in Korean.

---

### Section 1: Challenge Summary

Write:
- Challenge name, difficulty, one-line description in Korean
- Full `isSolved()` function code block, followed by a plain-Korean explanation of what it requires
- Contract structure table (filename | role in Korean)

---

### Section 2: Root Cause

Write in this order:
1. Plain-language analogy explaining the vulnerability without any jargon
2. Vulnerability class name (e.g. Reentrancy, Access Control, Oracle Manipulation)
3. Vulnerable code snippet with file:line reference
4. Line-by-line explanation in Korean of why each part is problematic

---

### Section 3: Threat Model / Threat Scenario

Reference: UPSide Academy Solidity Advanced lecture Appendix methodology.

Write:
- 6-axis classification table with Korean descriptions and code evidence per row:
  - Actor (acting subject / privilege holder)
  - Entity (component / service / boundary)
  - Asset (protected target — balances, state variables, etc.)
  - Flow (data / control movement path)
  - Status (state / precondition / lifecycle)
  - Control (permission / validation / policy)

- Threat scenario sentence using this template in Korean:
  ```
  [Control weakness] 때문에,
  [actor]가 [EntryPoint]를 통해
  [Entity/Feature]에 작용하여
  [Asset]에 영향을 줄 수 있다.
  ```

- Identify the matching Core Pattern (01–05):
  - Pattern 01: Actor → Entity → Asset
  - Pattern 02: Actor privilege separation violation
  - Pattern 03: Forced control between entities
  - Pattern 04: Control / Status conflict
  - Pattern 05: Trust Boundary crossing

- Step-by-step attack flow in Korean:
  ```
  Step 1: [attacker action]
    → Result: [state change]

  Step 2: [next action]
    → Result: [state change]

  Step N: isSolved() = true
  ```

---

### Section 4: Solution (Exploit)

Write:
- Strategy selection rationale in Korean — why this approach, referencing FP/TP triage result
- Attack prerequisites checklist in Korean
- Full exploit contract code with Korean inline comments explaining why each part was written this way
- `forge test` result block
- On-chain transaction hash and broadcast log summary in Korean

---

### Section 5: Flag

Write the captured flag value in a code block.

---

### Section 6: Thought Process

Write a narrative in Korean describing the entire journey from first reading the source to capturing the flag.

Must include:
- Which file was read first and why
- Where the first suspicion arose
- Which hypotheses were formed and later discarded as FP
- What evidence ultimately confirmed the TP
- Any obstacles during exploit development and how they were resolved

---

### Section 7: AI Contribution

Write a table in Korean with columns:
- Phase (1–4)
- Skill used
- What AI contributed specifically
- What the human directly decided

---

## Output

Write the completed report to:
```
challenges/{challenge-id}/report/solutions.md
```

Do NOT modify any other files.
Do NOT create writeup.md — this SKILL.md is the global writing guide.