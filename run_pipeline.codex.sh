#!/usr/bin/env bash
set -Eeuo pipefail

NAME="${1:-}"
if [[ -z "$NAME" ]]; then
  echo "Usage: ./run_pipeline.sh <challenge-suffix>"
  echo "Example: ./run_pipeline.sh necromancer"
  exit 1
fi

CHALLENGE="upside-4-${NAME}"
CHALLENGE_DIR="challenges/${CHALLENGE}"

echo "========================================"
echo "  Challenge: ${CHALLENGE}"
echo "========================================"

# ── parse info ────────────────────────────────────────────────────────────────
echo "[1/5] parse info"
python3 shared/scripts/parse_info.py "${CHALLENGE}"
source "${CHALLENGE_DIR}/.env"
echo "  [+] .env 로드 완료"

# ── network check (샌드박스 해제 상태에서 forge 네트워크 확인) ─────────────────
echo "[0/5] network check via codex (sandbox disabled)"
codex --dangerously-bypass-approvals-and-sandbox exec \
  "Run this shell command and report the result: curl -sf --max-time 5 https://upside.chainlight.com > /dev/null && echo 'NETWORK_OK' || echo 'NETWORK_FAIL'. If result is NETWORK_FAIL, stop and tell the user that Codex cannot reach upside.chainlight.com even with sandbox disabled, and the broadcast step will fail."

# ── Phase 1: threat modeling ──────────────────────────────────────────────────
echo "[2/5] threat modeling"
codex --ask-for-approval never exec \
  "AGENTS.md와 skills/threat-modeling/SKILL.md를 읽고, ${CHALLENGE_DIR}/source/ 파일을 분석해서 ${CHALLENGE_DIR}/notes/initial-observations.md 와 ${CHALLENGE_DIR}/notes/threat-model-scenarios.md 를 작성해줘."

# ── Phase 2a: static analysis ─────────────────────────────────────────────────
echo "[3/5] static analysis"
codex --ask-for-approval never exec resume --last \
  "skills/static-analysis/SKILL.md를 읽고, ${CHALLENGE_DIR}/notes/threat-model-scenarios.md 시나리오 기반으로 ${CHALLENGE_DIR}/source/ 를 분석해서 ${CHALLENGE_DIR}/notes/static-findings.md 를 작성해줘."

# ── Phase 3: fp/tp triage ─────────────────────────────────────────────────────
echo "[4/5] fp/tp triage"
codex --ask-for-approval never exec resume --last \
  "Read skills/fp-tp-evaluation/SKILL.md, based on ${CHALLENGE_DIR}/notes/threat-model-scenarios.md and ${CHALLENGE_DIR}/notes/static-findings.md ONLY (no dynamic test results available), classify each candidate as TP / FP / Inconclusive and write ${CHALLENGE_DIR}/notes/fp-tp-triage.md. For TP classification, use static code evidence only."

# ── Phase 4: exploit dev (샌드박스 해제 — 네트워크 필요) ──────────────────────
echo "[5/5] exploit dev"
codex --dangerously-bypass-approvals-and-sandbox exec resume --last \
  "Read skills/exploit-development/SKILL.md, based on ${CHALLENGE_DIR}/notes/fp-tp-triage.md TP candidates, write ${CHALLENGE_DIR}/poc/test/Solve.t.sol and run forge test --match-test testExploit -vvv, if test passes write ${CHALLENGE_DIR}/poc/script/Solve.s.sol, run forge script --broadcast using ${CHALLENGE_DIR}/.env, then curl \$FLAG_URL and save to ${CHALLENGE_DIR}/evidence/logs/flag-response.json."

echo "========================================"
echo "  Done: ${CHALLENGE}"
echo "========================================"