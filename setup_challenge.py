#!/usr/bin/env python3
"""
UPSide CTF - Challenge Workspace Setup Script

Usage:
    python setup_challenge.py <challenge-id>

Example:
    python setup_challenge.py upside-4-afterimage-transit
"""

import os
import sys
import subprocess

CHALLENGES_DIR = "challenges"


def run(cmd, cwd=None):
    print(f"  $ {cmd}")
    result = subprocess.run(cmd, shell=True, cwd=cwd)
    if result.returncode != 0:
        print(f"  [!] Command failed: {cmd}")
        sys.exit(1)


def setup_challenge(challenge_id: str):
    base = os.path.join(CHALLENGES_DIR, challenge_id)
    print(f"\n[*] Setting up workspace: {base}\n")

    # 1. 폴더 생성
    for d in [
        f"{base}/source",
        f"{base}/notes",
        f"{base}/evidence/logs",
        f"{base}/evidence/tx",
        f"{base}/report",
    ]:
        os.makedirs(d, exist_ok=True)
        print(f"  [+] Created: {d}")

    # 2. notes 초기 파일 생성
    notes_files = {
        "initial-observations.md": (
            f"# Initial Observations: {challenge_id}\n\n"
            "## File Structure\n\n## Success Condition\n\n## Initial Hypotheses\n"
        ),
        "threat-model-scenarios.md": (
            f"# Threat Model & Scenarios: {challenge_id}\n\n"
            "## 6-Axis Classification\n\n"
            "| Axis | Content |\n|------|---------|\n"
            "| Actor | |\n| Entity | |\n| Asset | |\n| Flow | |\n| Status | |\n| Control | |\n\n"
            "## Scenario Candidates\n\n### S-01\n"
            "> Due to [], [] can act on [] via [] and impact [].\n\n"
            "- EntryPoint: \n- Pattern: \n- Status: Unverified\n"
        ),
        "static-findings.md": (
            f"# Static Analysis Findings: {challenge_id}\n\n"
            "## Candidate Vulnerabilities\n\n"
            "| # | Function | Issue | Evidence | Status |\n"
            "|---|----------|-------|----------|--------|\n"
            "|   |          |       |          | Unverified |\n"
        ),
        "dynamic-test-runs.md": (
            f"# Dynamic Test Runs: {challenge_id}\n\n"
            "## Test Results\n\n"
            "| Test | Objective | Result | Interpretation |\n"
            "|------|-----------|--------|----------------|\n"
            "|      |           |        |                |\n"
        ),
        "fp-tp-triage.md": (
            f"# FP / TP Triage: {challenge_id}\n\n"
            "## Classification Table\n\n"
            "| # | Scenario | Classification | Evidence | Notes |\n"
            "|---|----------|----------------|----------|-------|\n"
            "|   |          | Unverified     |          |       |\n"
        ),
    }

    for filename, content in notes_files.items():
        path = os.path.join(base, "notes", filename)
        with open(path, "w", encoding="utf-8") as f:
            f.write(content)
        print(f"  [+] Created: {path}")

    # 3. README 생성
    readme_content = f"""# {challenge_id}

## Source Files

Place challenge-provided contract files directly under `source/`.

## Quick Start

```bash
# 1. Place challenge contracts under source/

# 2. Run local test
cd {base}/poc && forge test --match-test testExploit -vvv

# 3. Broadcast
forge script script/Solve.s.sol \\
  --rpc-url $RPC_URL \\
  --private-key $PRIVATE_KEY \\
  --broadcast -vvvv

# 4. Capture flag
curl $FLAG_URL
```

See `notes/` for analysis progress.
"""
    with open(os.path.join(base, "README.md"), "w", encoding="utf-8") as f:
        f.write(readme_content)
    print(f"  [+] Created: {base}/README.md")

    # 4. forge init + Solve 파일 세팅
    poc_path = os.path.join(base, "poc")
    print(f"\n[*] Running forge init in {poc_path}")
    run("forge init poc --no-git", cwd=base)

    templates = {
        "src/Solve.sol": """\
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

contract Solve {
    // TODO: implement exploit
}
""",
        "test/Solve.t.sol": """\
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";

contract SolveTest is Test {
    function setUp() public {}

    function testExploit() public {
        // TODO: implement exploit logic
    }
}
""",
        "script/Solve.s.sol": """\
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Script.sol";

contract Solve is Script {
    function run() external {
        vm.startBroadcast(vm.envUint("PRIVATE_KEY"));

        // TODO: implement on-chain exploit

        vm.stopBroadcast();
    }
}
""",
    }

    for old in ["src/Counter.sol", "test/Counter.t.sol", "script/Counter.s.sol"]:
        path = os.path.join(poc_path, old)
        if os.path.exists(path):
            os.remove(path)

    for rel_path, content in templates.items():
        with open(os.path.join(poc_path, rel_path), "w", encoding="utf-8") as f:
            f.write(content)
        print(f"  [+] Created: poc/{rel_path}")

    # 5. 최종 구조 출력
    print(f"\n[+] Done! Workspace structure:\n")
    for root, dirs, files in os.walk(base):
        dirs[:] = [d for d in dirs if d not in ("lib", ".git")]
        level = root.replace(base, "").count(os.sep)
        print(f"{'    ' * level}{os.path.basename(root)}/")
        for file in files:
            print(f"{'    ' * (level + 1)}{file}")

    print(f"""
[!] Next steps:
    1. Place challenge contracts under: {base}/source/
    2. Edit: {base}/notes/initial-observations.md
    3. cd {base}/poc && forge test --match-test testExploit -vvv
""")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("Usage: python setup_challenge.py <challenge-id>")
        sys.exit(1)

    setup_challenge(sys.argv[1])