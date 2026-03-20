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

echo "[0/7] setup challenge workspace"
if [ ! -d "${CHALLENGE_DIR}" ]; then
  python3 setup_challenge.py "${CHALLENGE}"
  echo "  [+] 작업 폴더 생성 완료"
  echo "  [!] source/ 폴더에 문제 파일을 넣은 후 Enter를 눌러주세요..."
  read -r
else
  echo "  [*] 이미 존재하는 폴더: ${CHALLENGE_DIR} (건너뜀)"
fi

echo "[1/6] parse info"
python3 shared/scripts/parse_info.py "${CHALLENGE}"
source "${CHALLENGE_DIR}/.env"
echo "  [+] .env 로드 완료"


echo "[0/6] network check"
codex --dangerously-bypass-approvals-and-sandbox exec \
  "Run: curl -sf --max-time 5 https://upside.chainlight.com > /dev/null && echo 'NETWORK_OK' || echo 'NETWORK_FAIL'"

# ── 분석 단계: codex ──────────────────────────────────────────────────────────
echo "[2/6] threat modeling (codex)"
codex --ask-for-approval never exec \
  "AGENTS.md와 skills/threat-modeling/SKILL.md를 읽고, ${CHALLENGE_DIR}/source/ 파일을 분석해서 ${CHALLENGE_DIR}/notes/initial-observations.md 와 ${CHALLENGE_DIR}/notes/threat-model-scenarios.md 를 작성해줘."

echo "[3/6] static analysis (codex)"
codex --ask-for-approval never exec resume --last \
  "skills/static-analysis/SKILL.md를 읽고, ${CHALLENGE_DIR}/notes/threat-model-scenarios.md 시나리오 기반으로 ${CHALLENGE_DIR}/source/ 를 분석해서 ${CHALLENGE_DIR}/notes/static-findings.md 를 작성해줘."

echo "[4/6] fp/tp triage (codex)"
codex --ask-for-approval never exec resume --last \
  "Read skills/fp-tp-evaluation/SKILL.md, based on ${CHALLENGE_DIR}/notes/threat-model-scenarios.md and ${CHALLENGE_DIR}/notes/static-findings.md ONLY, classify each candidate as TP / FP / Inconclusive and write ${CHALLENGE_DIR}/notes/fp-tp-triage.md."

# ── 코드 작성 + 테스트 루프: claude ──────────────────────────────────────────
echo "[5/6] exploit dev + test loop (claude)"
claude -p "Read skills/exploit-development/SKILL.md. Based on ${CHALLENGE_DIR}/notes/fp-tp-triage.md TP candidates:
1. Write ${CHALLENGE_DIR}/poc/src/Solve.sol       ← exploit contract
2. Write ${CHALLENGE_DIR}/poc/test/Solve.t.sol    ← imports src/Solve.sol
3. Write ${CHALLENGE_DIR}/poc/script/Solve.s.sol  ← imports src/Solve.sol
4. Run: forge test --match-test testExploit -vvv
5. If test FAILS, analyze the error, fix the files, and re-run. Repeat until test passes.
6. Once test passes, stop. Do NOT run forge script --broadcast." \
  --allowedTools "Read,Write,Bash" \
  --output-format text --verbose

# ── broadcast only: codex ─────────────────────────────────────────────────────
echo "[6/6] broadcast (codex)"
codex --dangerously-bypass-approvals-and-sandbox exec \
  "Run forge script --broadcast using ${CHALLENGE_DIR}/.env, then curl \$FLAG_URL and save to ${CHALLENGE_DIR}/evidence/logs/flag-response.json."
  

# ── Phase 5: generate solutions.md (codex) ────────────────────────────────────
echo "[7/7] generate solutions.md (codex)"
codex --ask-for-approval never exec \
  "Read skills/writeup-guide/SKILL.md for writing instructions, then read all files under ${CHALLENGE_DIR}/notes/, ${CHALLENGE_DIR}/poc/src/Solve.sol, ${CHALLENGE_DIR}/poc/test/Solve.t.sol, ${CHALLENGE_DIR}/poc/script/Solve.s.sol, ${CHALLENGE_DIR}/evidence/tx/broadcast-output.txt, ${CHALLENGE_DIR}/evidence/logs/flag-response.json, and generate ${CHALLENGE_DIR}/report/solutions.md in Korean following the structure defined in skills/writeup-guide/SKILL.md."
echo "========================================"
echo "  Done: ${CHALLENGE}"
echo "========================================"