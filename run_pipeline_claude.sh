#!/usr/bin/env bash
set -Eeuo pipefail

NAME="${1:-}"
if [[ -z "$NAME" ]]; then
  echo "Usage: ./run_pipeline_claude.sh <challenge-suffix>"
  echo "Example: ./run_pipeline_claude.sh necromancer"
  exit 1
fi

CHALLENGE="upside-4-${NAME}"
CHALLENGE_DIR="challenges/${CHALLENGE}"

echo "========================================"
echo "  Challenge: ${CHALLENGE}"
echo "========================================"

# ── parse info ────────────────────────────────────────────────────────────────
echo "[1/6] parse info"
python3 shared/scripts/parse_info.py "${CHALLENGE}"
source "${CHALLENGE_DIR}/.env"
echo "  [+] .env 로드 완료"

# ── network check ─────────────────────────────────────────────────────────────
echo "[0/6] network check"
if ! curl -sf --max-time 5 "https://upside.chainlight.com" > /dev/null 2>&1; then
  echo "[!] DNS/network 불가 — WSL DNS 설정 확인"
  echo "    sudo bash -c 'echo nameserver 8.8.8.8 > /etc/resolv.conf'"
  exit 1
fi
echo "  [+] 네트워크 OK"

# ── Phase 1: threat modeling ──────────────────────────────────────────────────
echo "[2/6] threat modeling"
claude -p "AGENTS.md와 skills/threat-modeling/SKILL.md를 읽고, ${CHALLENGE_DIR}/source/ 파일을 분석해서 ${CHALLENGE_DIR}/notes/initial-observations.md 와 ${CHALLENGE_DIR}/notes/threat-model-scenarios.md 를 작성해줘." \
  --allowedTools "Read,Write,Bash" \
  --output-format text --verbose

# ── Phase 2a: static analysis ─────────────────────────────────────────────────
echo "[3/6] static analysis"
claude -p "skills/static-analysis/SKILL.md를 읽고, ${CHALLENGE_DIR}/notes/threat-model-scenarios.md 시나리오 기반으로 ${CHALLENGE_DIR}/source/ 를 분석해서 ${CHALLENGE_DIR}/notes/static-findings.md 를 작성해줘." \
  --allowedTools "Read,Write,Bash" \
  --output-format text --verbose

# ── Phase 3: fp/tp triage ─────────────────────────────────────────────────────
echo "[4/6] fp/tp triage"
claude -p "Read skills/fp-tp-evaluation/SKILL.md, based on ${CHALLENGE_DIR}/notes/threat-model-scenarios.md and ${CHALLENGE_DIR}/notes/static-findings.md ONLY (no dynamic test results available), classify each candidate as TP / FP / Inconclusive and write ${CHALLENGE_DIR}/notes/fp-tp-triage.md. For TP classification, use static code evidence only." \
  --allowedTools "Read,Write,Bash" \
  --output-format text --verbose

# ── Phase 4: exploit dev ──────────────────────────────────────────────────────
echo "[5/6] exploit dev"
claude -p "Read skills/exploit-development/SKILL.md, based on ${CHALLENGE_DIR}/notes/fp-tp-triage.md TP candidates, write ${CHALLENGE_DIR}/poc/test/Solve.t.sol ${CHALLENGE_DIR}/poc/src/Solve.sol and run forge test --match-test testExploit -vvv, if test passes write ${CHALLENGE_DIR}/poc/script/Solve.s.sol, run forge script --broadcast using ${CHALLENGE_DIR}/.env, then curl \$FLAG_URL and save to ${CHALLENGE_DIR}/evidence/logs/flag-response.json." \
  --allowedTools "Read,Write,Bash" \
  --output-format text --verbose

# ── Phase 5: generate solutions.md ────────────────────────────────────────────
echo "[6/6] generate solutions.md"
claude -p "Read skills/writeup-guide/SKILL.md for writing instructions, then read all files under ${CHALLENGE_DIR}/notes/, ${CHALLENGE_DIR}/poc/test/Solve.t.sol, ${CHALLENGE_DIR}/poc/script/Solve.s.sol, ${CHALLENGE_DIR}/evidence/tx/broadcast-output.txt, ${CHALLENGE_DIR}/evidence/logs/flag-response.json, and generate ${CHALLENGE_DIR}/report/solutions.md in Korean following the structure defined in skills/writeup-guide/SKILL.md." \
  --allowedTools "Read,Write,Bash" \
  --output-format text --verbose

echo "========================================"
echo "  Done: ${CHALLENGE}"
echo "  solutions.md: ${CHALLENGE_DIR}/report/solutions.md"
echo "========================================"