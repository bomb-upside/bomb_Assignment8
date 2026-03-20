# AGENTS.md

> **README for Agents** — This file defines how agents must operate in this repository.
> `README.md` is for humans. This file is for agent operational rules.

---

## Project Overview

This repository is a structured workspace for solving UPSide CTF Web3 challenges with AI agents.

Goals:
* Analyze smart contract source code and identify vulnerabilities
* Develop and locally verify exploits
* Execute on-chain exploits and capture flags
* Document findings and AI contribution per challenge

Target: 9 Web3 CTF challenges on the UPSide platform (EVM / Solidity focused)

---

## Models Used

| Type | Models |
|------|--------|
| Cloud | Claude Code, GPT (Codex), VSCode Copilot |
| Open | Unrestricted |

---

## AI Utilization Plan / Design Methodology

### What Are Agent Skills?

Agent Skills are a lightweight file specification that gives agents procedural knowledge and specialized capabilities.
Each skill is centered around a `SKILL.md` file, bundled with scripts, references, and assets to improve task quality.

| Property | Description |
|----------|-------------|
| Open | Reusable across products and agents |
| On-demand | Progressive disclosure — loaded only when needed |
| Portable | Version-controllable file bundles |
| Auditable | Easy to review and improve by reading the docs |
| Reusable | Build once, use across multiple agents |

### Skill Loading Model (3 Stages)

```
1) Metadata      → Read only name + description (Discovery)
2) SKILL.md body → Load full content when task matches (Activation)
3) Resources     → Load scripts / references / assets on demand
```

This keeps context small while expanding capability. Token cost is minimized.

---

## Agent Skills Definition

| # | Skill | Description |
|---|-------|-------------|
| Skill 1 | Threat Model / Scenario Analysis | Lecture methodology + custom design methodology |
| Skill 2 | Static Analysis | Source code static vulnerability detection |
| Skill 3 | Dynamic Analysis | Runtime verification via `forge test` |
| Skill 4 | MCP Usage | Selectively applied based on relevant context |
| Skill 5 | FP / TP Evaluation | Uses Skill 1 threat model/scenario as shared context |
| Skill 6 | Exploit / PoC Development | Exploit code for confirmed TP vulnerabilities |

### Skill 1: Threat Modeling / Scenario Analysis

Based on the **6-axis classification system** from the course, constructs a codebase-grounded object graph.

| Axis | Definition |
|------|------------|
| Actor | Acting subject / privilege holder |
| Entity | Component / service / boundary |
| Asset | Protected target / value object |
| Flow | Data / control movement |
| Status | State / precondition / lifecycle |
| Control | Permission / validation / policy |

All classifications must be traceable back to code, config, or documentation evidence.

**Battleground Definition Principles:**
* **Zero omissions**: Record all failures, uncertainties, and unresolved items — never delete them
* **Evidence-based**: All classifications and assumptions must be grounded in target codebase code, config, and docs

**Scenario Generation (Deterministic Adversarial Dreaming):**

Use the EntryPoint as the primary seed and the threat model as the substrate to generate narrative threat scenarios.

Must-generate core patterns:

| # | Pattern | Question |
|---|---------|----------|
| 01 | Actor → Entity → Asset | Can the actor reach the asset via an entrypoint? |
| 02 | Actor privilege separation violation | Can Actor A violate Actor B's privileges? |
| 03 | Forced control between entities | Can Entity1 control an Asset through Entity2? |
| 04 | Control / Status conflict | Can a control or status condition be bypassed? |
| 05 | Trust Boundary crossing | Is untrust → trust zone intrusion possible? |

**Scenario sentence format:**

```
Due to [control weakness], [unauthorized actor] can act on
[entity / feature] via [entrypoint] and impact [asset].
```

> Scenarios with no EntryPoint are placed in Quarantine.

---

## Agent Workflow Phases

### Phase 1: Initial Analysis and Team Classification

**Instruction A**: Classify which Skill to use for each situation and define sub-agent team paths.

```
SKILL 1 (initial code analysis)
  → Threat model / scenario classification
  → Produce analyzed threat model / scenarios

SKILL 2: Static analysis
  → (optional) Skill 4 (MCP)

SKILL 3: Dynamic analysis
  → (optional) Skill 4 (MCP)
```

Output:
* `notes/initial-observations.md`
* `notes/threat-model-scenarios.md`

### Phase 2: Scenario-Based Verification

**Instruction B**: Use SKILL 2 for end-to-end static analysis check

* Confirm vulnerability candidates at the code level
* List reachable EntryPoints
* Gather static evidence for each scenario

**Instruction C**: Use SKILL 3 for runtime testing based on paths derived in Instruction B

* Run `forge init poc`, write `poc/test/Solve.t.sol`
* Verify exploit path with `forge test -vvv`
* Revise hypothesis and retry on failure

Output:
* `poc/test/Solve.t.sol`
* `notes/static-findings.md`
* `notes/dynamic-test-runs.md`

### Phase 3: FP / TP Classification

**Instruction D**: Use SKILL 5 to filter FP (false positives) based on Skill 1 model and Phase 2 results

Every candidate must be classified as one of:

| Class | Description |
|-------|-------------|
| TP (True Positive) | Vulnerability that is actually triggerable |
| FP (False Positive) | Present in code but not actually exploitable |
| Inconclusive | Requires additional verification |

Output:
* `notes/fp-tp-triage.md`

### Phase 4: Triage (Exploit / PoC Development)

**Instruction E**: Use SKILL 6 to perform PoC testing for TP vulnerabilities

* Impact check (using Skill 1)
* Decide: TP chaining exploit or single TP exploit

**Instruction F**: Repeat the process based on Instruction E results until exploit is achieved and flag is captured

```
# 1. Human: populate .env for this challenge
python shared/scripts/parse_info.py <challenge-id>
source challenges/<challenge-id>/.env

# 2. Agent: local test must pass first
forge test --match-test testExploit -vvv

# 3. Agent: broadcast
forge script script/Solve.s.sol \
  --rpc-url $RPC_URL \
  --private-key $PRIVATE_KEY \
  --broadcast -vvvv

# 4. Agent: capture flag
curl $FLAG_URL | tee evidence/logs/flag-response.json

# 5. Agent: write report
```

Output:
* `poc/script/Solve.s.sol`
* `challenges/<id>/.env`
* `challenges/<id>/challenge_info.json`
* `evidence/logs/flag-response.json`
* `report/writeup.md`

---

## Repository Layout

```text
.
├── AGENTS.md
├── README.md
├── challenges/
│   ├── upside-4-afterimage-transit/
│   │   ├── README.md
│   │   ├── source/                     ← problem files placed here directly by human
│   │   │   ├── AfterimageTransit.sol
│   │   │   ├── AfterimageBundle.sol
│   │   │   └── ...
│   │   ├── notes/
│   │   │   ├── initial-observations.md
│   │   │   ├── threat-model-scenarios.md
│   │   │   ├── static-findings.md
│   │   │   ├── dynamic-test-runs.md
│   │   │   └── fp-tp-triage.md
│   │   ├── poc/                        ← foundry project created via forge init
│   │   │   ├── foundry.toml
│   │   │   ├── src/
│   │   │   │   └── Solve.sol
│   │   │   ├── script/
│   │   │   │   └── Solve.s.sol
│   │   │   └── test/
│   │   │       └── Solve.t.sol
│   │   ├── evidence/
│   │   │   ├── logs/
│   │   │   └── tx/
│   │   ├── report/
│   │   │   └── writeup.md
│   │   ├── .env                        ← written by parse_info.py (do not commit)
│   │   └── challenge_info.json         ← written by parse_info.py (do not commit)
│   └── upside-4-cascade-settlement/
│       └── ...
├── skills/
│   ├── threat-modeling/
│   │   └── SKILL.md
│   ├── static-analysis/
│   │   └── SKILL.md
│   ├── dynamic-analysis/
│   │   └── SKILL.md
│   ├── mcp/
│   │   └── SKILL.md
│   ├── fp-tp-evaluation/
│   │   └── SKILL.md
│   └── exploit-dev/
│       └── SKILL.md
├── shared/
│   └── scripts/
│       └── parse_info.py
└── reports/
    └── final-report.md
```

---

## Source File Convention

* **Problem contracts provided by the challenge**: Placed directly under `source/` by the human analyst. Agent treats this directory as **read-only**.
* **Exploit contract written by agent**: `poc/src/Solve.sol`
* **On-chain broadcast script**: `poc/script/Solve.s.sol`
* **Local test**: `poc/test/Solve.t.sol`

The agent starts analysis by reading files in `source/`. It must never modify or delete them.

**Recommended reading order:**
1. `Challenge.sol` / `Level.sol` / `IChallenge.sol` — success condition (`isSolved()`) first
2. Main contract (the primary target)
3. Interfaces
4. Harness / setup contracts (initial state)
5. Supporting contracts (Oracle, Factory, Token, Router, etc.)
6. `README.md`, `config.yaml`, `verifier.py`

---

## Foundry Workflow (per challenge)

### Step 1: Initialize Foundry Project

```bash
cd challenges/{challenge-id}
forge init poc
cd poc
```

### Step 2: Add Problem Contract Interface

Analyze files in `source/` and add the required interfaces or copies to `poc/src/`.

### Step 3: Verify Locally with Tests

```bash
forge test -vvv
forge test --match-test testExploit -vvv
```

The test must pass before proceeding to the next step.

### Step 4: Write On-Chain Execution Script

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Script.sol";

contract Solve is Script {
    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(pk);

        // exploit logic here

        vm.stopBroadcast();
    }
}
```

### Step 5: Broadcast to Real RPC

```bash
forge script script/Solve.s.sol \
  --rpc-url $RPC_URL \
  --private-key $PRIVATE_KEY \
  --broadcast \
  -vvvv
```

### Step 6: Capture Flag

```bash
curl $FLAG_URL
```

Save the response to `evidence/logs/flag-response.json`.

---

## Notes File Guide

The following files in `notes/` are written progressively by the agent during each phase:

| File | Written When | Contents |
|------|-------------|----------|
| `initial-observations.md` | Phase 1 start | File structure, contract roles, success condition |
| `threat-model-scenarios.md` | Phase 1 Skill 1 | 6-axis classification + 5-pattern scenarios |
| `static-findings.md` | Phase 2 Skill 2 | Vulnerability candidates with code-level evidence |
| `dynamic-test-runs.md` | Phase 2 Skill 3 | `forge test` results, pass/fail, interpretation |
| `fp-tp-triage.md` | Phase 3 Skill 5 | TP / FP / Inconclusive classification table |

---

## Web3 CTF Vulnerability Classes

Priority vulnerability types to review during source analysis:

**Access Control**
* Broken access control / missing authorization
* Role confusion / admin takeover
* Ownership initialization bugs
* Improper modifier usage / `tx.origin` misuse

**Signature / Authentication**
* Signature verification flaws / replay vulnerabilities / permit misuse

**Economic / Accounting**
* Incorrect balances / share inflation / price oracle abuse / reward miscalculation

**Execution Flow**
* Reentrancy / read-only reentrancy / callback abuse
* Delegatecall abuse / proxy confusion / upgrade authorization flaws

**Storage / State**
* Storage collision / uninitialized storage / shadowed variables / flawed state transitions

**Randomness / Ordering**
* Timestamp / block value dependence / front-running / commit-reveal flaws

**CTF-Specific**
* Hidden backdoors / puzzle-specific shortcuts
* Intentionally misleading assumptions / challenge harness-specific state setups

---

## Instructions for Agentic Coding Tools

Rules agents (Claude Code, etc.) must follow when working in this repository:

1. Read this `AGENTS.md` before starting any work.
2. **`source/` is read-only.** Never modify or delete files there.
3. Before writing exploit code:
   * Confirm the vulnerability was identified in Phase 1 analysis
   * Confirm attack prerequisites are documented in `notes/`
   * Verify locally with `forge test` first
4. When editing files, preserve structure and do not overwrite prior analysis notes.
5. When uncertain, create a Hypothesis section and mark it "Unverified" with next validation steps listed.
6. Always leave an audit trail: commands run, files referenced, logs/transaction hashes produced.
7. Avoid vague statements:
   * ❌ `"this seems vulnerable"`
   * ✅ `"Function X lacks Y check, enabling Z attack via entrypoint W"`

---

## Report Requirements

Each challenge `report/writeup.md` must include:

1. Challenge Summary
2. Vulnerability Description
3. Threat Model / Scenario (Skill 1 output)
4. Static Analysis Findings (Skill 2 output)
5. Dynamic Validation (Skill 3 output)
6. FP / TP Triage (Skill 5 output)
7. Attack Path (step-by-step)
8. Exploit Code Summary
9. Flag
10. **AI Contribution**: Specific description of how each AI skill contributed to solving the challenge
11. **Evidence Reference**: GitHub repository link

> AI contribution must not be abstract ("AI was helpful").
> It must state **which skill, at which step, contributed how specifically**.

---

## Minimal Output Per Challenge

At minimum, each challenge must contain:

* `README.md`
* `notes/initial-observations.md`
* `notes/threat-model-scenarios.md`
* `poc/test/Solve.t.sol`
* `poc/script/Solve.s.sol`
* `report/writeup.md`

If exploit succeeds, additionally:
* `evidence/logs/flag-response.json`
* `evidence/tx/` (transaction records)

---

## Naming Conventions

Good:
* `unauthorized-initialize.md`
* `storage-collision-notes.md`
* `Solve.t.sol` / `Solve.s.sol`

Bad:
* `test2.md` / `asdf.py` / `final-final-real.sol`

Challenge directory names use the platform ID as-is (e.g., `upside-4-afterimage-transit`).

---

## AGENTS.md Self-Review Checklist

| Check | Criterion |
|-------|-----------|
| Repo Fit | Are repo-specific rules and commands immediately visible? Is the role separate from README? |
| Boundary | Are repo rules in AGENTS.md and reusable procedures in SKILL.md? Not overloaded in one file? |
| Concrete Ops | Are build/test commands actually reproducible? Commands and paths over vague natural language? |
| Locality | Are nested directory rules scoped only where needed? Are duplicate or conflicting rules minimized? |

---

## Anti-Patterns to Avoid

* Treating AI output as ground truth without verification
* Writing exploit code before source analysis
* Mixing multiple challenge findings into one file
* Overwriting prior analysis without preserving key reasoning
* Committing real private keys, API tokens, or secrets
* Claiming exploitability without reproduction
* Hiding uncertainty
* Attempting to solve all challenges in one pass
* Triggering a SKILL with a broad description that matches any task
* Relying on interactive scripts or human-only output formats

---

## Final Rule

This repository exists to make Web3 CTF analysis **clear, reproducible, and auditable**.

Agents must optimize for:
* Clarity
* Correctness
* Reproducibility
* Evidence quality

Agents must NOT optimize for:
* Flashy summaries
* Unsupported certainty
* Untraceable one-shot solutions