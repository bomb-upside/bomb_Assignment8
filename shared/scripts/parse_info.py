#!/usr/bin/env python3
"""
UPSide CTF - Parse Challenge Info (Single Challenge)

Usage:
    python parse_info.py <challenge-id>

Example:
    python parse_info.py upside-4-afterimage-transit
    python parse_info.py upside-4-cascade-settlement

What it does:
    1. Loads token (hardcoded → TOKEN file → env var)
       If token is missing or invalid, prompts user to paste a new one
    2. Calls GET /api/challenges to find the challenge
    3. Terminates existing RPC session if present, then creates a new one
    4. Calls the info URL to get contract address, user address, private key
    5. Writes challenges/<challenge-id>/.env
    6. Writes challenges/<challenge-id>/challenge_info.json
"""

import os
import sys
import re
import json
import urllib.request
import urllib.error

BASE_URL = "https://upside.chainlight.com"

# ── 토큰 하드코딩 ──────────────────────────────────────────────────────────────
# 토큰이 만료되면 스크립트 실행 시 자동으로 새 토큰을 입력받습니다.
HARDCODED_TOKEN = ""  # ← 여기에 토큰 붙여넣기 (선택사항)


# ── token helpers ──────────────────────────────────────────────────────────────

def _token_file_path() -> str:
    return os.path.join(os.path.dirname(os.path.abspath(__file__)), "TOKEN")


def _save_token(token: str):
    """TOKEN 파일과 스크립트 내 HARDCODED_TOKEN을 동시에 업데이트."""
    # TOKEN 파일 저장
    with open(_token_file_path(), "w", encoding="utf-8") as f:
        f.write(token)

    # HARDCODED_TOKEN 업데이트
    script_path = os.path.abspath(__file__)
    with open(script_path, "r", encoding="utf-8") as f:
        content = f.read()
    new_content = re.sub(
        r'HARDCODED_TOKEN\s*=\s*"[^"]*"',
        f'HARDCODED_TOKEN = "{token}"',
        content
    )
    with open(script_path, "w", encoding="utf-8") as f:
        f.write(new_content)


def _prompt_new_token(reason: str = "") -> str:
    """사용자에게 새 토큰을 입력받아 저장하고 반환."""
    print()
    if reason:
        print(f"  [!] {reason}")
    print("  [*] 새 토큰을 입력해주세요.")
    print("      브라우저 F12 → Console → localStorage.getItem('token') 복사 후 붙여넣기")
    print()
    try:
        token = input("  새 토큰 > ").strip()
    except (EOFError, KeyboardInterrupt):
        print("\n[!] 취소됨")
        sys.exit(0)

    if not token:
        print("  [!] 토큰이 비어있습니다. 종료합니다.")
        sys.exit(1)

    _save_token(token)
    print(f"  [+] 토큰 저장 완료")
    return token


def load_token() -> str:
    """토큰 우선순위: 하드코딩 → TOKEN 파일 → 환경변수 → 사용자 입력"""
    if HARDCODED_TOKEN.strip():
        return HARDCODED_TOKEN.strip()

    token_file = _token_file_path()
    if os.path.exists(token_file):
        with open(token_file, "r", encoding="utf-8") as f:
            token = f.read().strip()
        if token:
            return token

    token = os.environ.get("TOKEN", "").strip()
    if token:
        return token

    # 토큰이 없으면 바로 입력받기
    return _prompt_new_token("토큰을 찾을 수 없습니다.")


# ── api helpers ────────────────────────────────────────────────────────────────

def api_get(path: str, token: str) -> dict:
    url = f"{BASE_URL}{path}"
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(req) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8")
        raise urllib.error.HTTPError(e.url, e.code, body, e.headers, None)


def api_post(path: str, token: str, data: dict = None) -> dict:
    url = f"{BASE_URL}{path}"
    payload = json.dumps(data or {}).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=payload,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        }
    )
    try:
        with urllib.request.urlopen(req) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8")
        raise urllib.error.HTTPError(e.url, e.code, body, e.headers, None)


def api_delete(path: str, token: str) -> int:
    """DELETE 요청. HTTP 상태코드 반환."""
    url = f"{BASE_URL}{path}"
    req = urllib.request.Request(
        url,
        method="DELETE",
        headers={"Authorization": f"Bearer {token}"}
    )
    try:
        with urllib.request.urlopen(req) as resp:
            return resp.status
    except urllib.error.HTTPError as e:
        return e.code


# ── challenge helpers ──────────────────────────────────────────────────────────

def fetch_challenges(token: str) -> list:
    """챌린지 목록을 가져온다. 401/403이면 토큰 재입력 후 재시도."""
    try:
        raw = api_get("/api/challenges", token)
    except urllib.error.HTTPError as e:
        if e.code in (401, 403):
            token = _prompt_new_token(f"토큰이 만료되었거나 유효하지 않습니다. (HTTP {e.code})")
            # 재시도
            try:
                raw = api_get("/api/challenges", token)
            except urllib.error.HTTPError as e2:
                print(f"[!] 재시도 실패: HTTP {e2.code}")
                sys.exit(1)
        else:
            print(f"[!] GET /api/challenges -> HTTP {e.code}: {e.reason}")
            sys.exit(1)

    if isinstance(raw, dict):
        return raw.get("challenges") or raw.get("data") or list(raw.values())[0]
    return raw


def delete_rpc_session(api_id: str, token: str):
    """기존 RPC 세션 종료 — DELETE /api/rpc/kill 사용."""
    path = "/api/rpc/kill"
    url = f"{BASE_URL}{path}"
    req = urllib.request.Request(
        url,
        method="DELETE",
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        }
    )
    try:
        with urllib.request.urlopen(req) as resp:
            print(f"  [+] 기존 RPC 세션 종료됨 (HTTP {resp.status})")
    except urllib.error.HTTPError as e:
        if e.code == 404:
            print("  [*] 활성 세션 없음 (404)")
        else:
            body = e.read().decode("utf-8")
            print(f"  [!] DELETE {path} -> HTTP {e.code}: {body[:100]}")


def get_rpc_session(api_id: str, token: str) -> dict:
    """기존 RPC 세션 종료 후 새 세션 발급."""
    path = f"/api/challenges/{api_id}/rpc"

    print("  [*] 기존 RPC 세션 종료 중...")
    delete_rpc_session(api_id, token)

    print("  [*] 새 RPC 세션 발급 중...")
    try:
        data = api_post(path, token)
        print("  [+] RPC session created")
        return data
    except urllib.error.HTTPError as e:
        if e.code in (401, 403):
            # 토큰 만료 → 재입력 후 재시도
            token = _prompt_new_token(f"RPC 세션 발급 중 인증 실패 (HTTP {e.code})")
            try:
                data = api_post(path, token)
                print("  [+] RPC session created (retry)")
                return data
            except urllib.error.HTTPError as e2:
                print(f"[!] 재시도 실패: HTTP {e2.code}: {e2.reason}")
                sys.exit(1)
        elif e.code == 400:
            try:
                body_data = json.loads(e.reason)
                if body_data.get("rpc_url"):
                    print("  [+] Reusing existing RPC session")
                    return body_data
            except Exception:
                pass
            print(f"[!] HTTP 400: {e.reason}")
            sys.exit(1)
        else:
            print(f"[!] POST {path} -> HTTP {e.code}: {e.reason}")
            sys.exit(1)


def get_contract_info(info_url: str, token: str) -> dict:
    req = urllib.request.Request(info_url, headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(req) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            return data.get("message", data)
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8")
        print(f"[!] GET {info_url} -> HTTP {e.code}: {body}")
        sys.exit(1)


# ── file helpers ───────────────────────────────────────────────────────────────

def write_env(challenge_dir: str, env_vars: dict):
    env_path = os.path.join(challenge_dir, ".env")
    with open(env_path, "w", encoding="utf-8") as f:
        for k, v in env_vars.items():
            f.write(f"{k}={v}\n")
    print(f"  [+] Written: {env_path}")


def write_json(challenge_dir: str, data: dict):
    json_path = os.path.join(challenge_dir, "challenge_info.json")
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
    print(f"  [+] Written: {json_path}")


# ── main ───────────────────────────────────────────────────────────────────────

def main():
    if len(sys.argv) < 2:
        print("Usage: python parse_info.py <challenge-id>")
        print()
        print("Examples:")
        print("  python parse_info.py upside-4-afterimage-transit")
        print("  python parse_info.py upside-4-cascade-settlement")
        sys.exit(1)

    challenge_id = sys.argv[1].strip()
    print(f"\n[*] Challenge: {challenge_id}\n")

    # ── 1. Token ───────────────────────────────────────────────────────────────
    token = load_token()
    print("  [+] Token loaded")

    # ── 2. Challenge list ──────────────────────────────────────────────────────
    print("  [*] Fetching challenge list...")
    challenge_list = fetch_challenges(token)

    matched = None
    for c in challenge_list:
        for field in ("id", "slug", "name", "challenge_id"):
            if str(c.get(field, "")).lower() == challenge_id.lower():
                matched = c
                break
        if matched:
            break

    if matched is None:
        print(f"\n[!] '{challenge_id}' not found.")
        print("\n    Available challenges:")
        for c in challenge_list:
            cid = c.get("id") or c.get("slug") or c.get("name")
            cname = c.get("name") or c.get("title") or ""
            print(f"      - {cid}  ({cname})")
        sys.exit(1)

    api_id = matched.get("id") or matched.get("challenge_id") or challenge_id
    c_name = matched.get("name") or matched.get("title") or challenge_id
    print(f"  [+] Found: {c_name}  (api id: {api_id})")

    # ── 3. RPC session ─────────────────────────────────────────────────────────
    session = get_rpc_session(api_id, token)

    rpc_url  = session.get("rpc_url", "")
    info_url = session.get("info_url", "")
    flag_url = session.get("flag_url", "")

    if not rpc_url:
        print(f"[!] rpc_url missing from session response: {session}")
        sys.exit(1)

    print(f"  [+] RPC URL : {rpc_url}")

    # ── 4. Contract info ───────────────────────────────────────────────────────
    print("  [*] Fetching contract info...")
    info = get_contract_info(info_url, token)

    contract_address = (
        info.get("level_contract_address")
        or info.get("contract_address")
        or ""
    )
    user_address = info.get("user_address", "")
    private_key  = (
        info.get("user_private_key")
        or info.get("private_key")
        or ""
    )

    if not contract_address:
        print(f"[!] contract_address missing from info: {info}")
        sys.exit(1)

    pk_display = f"{private_key[:10]}...{private_key[-4:]}" if len(private_key) > 14 else private_key
    print(f"  [+] Contract : {contract_address}")
    print(f"  [+] User     : {user_address}")
    print(f"  [+] PK       : {pk_display}")

    # ── 5. Write files ─────────────────────────────────────────────────────────
    challenge_dir = os.path.join("challenges", challenge_id)

    if not os.path.isdir(challenge_dir):
        print(f"\n[!] Directory not found: {challenge_dir}")
        print(f"    Run first: python setup_challenge.py {challenge_id}")
        sys.exit(1)

    env_vars = {
        "RPC_URL":          rpc_url,
        "INFO_URL":         info_url,
        "FLAG_URL":         flag_url,
        "CONTRACT_ADDRESS": contract_address,
        "USER_ADDRESS":     user_address,
        "PRIVATE_KEY":      private_key,
    }
    write_env(challenge_dir, env_vars)
    write_json(challenge_dir, {"challenge_id": challenge_id, "session": session, "info": info})

    # ── 6. Summary ─────────────────────────────────────────────────────────────
    print(f"""
[+] Done!

    Challenge    : {challenge_id}
    Contract     : {contract_address}
    User address : {user_address}
    RPC URL      : {rpc_url}
    Flag URL     : {flag_url}

    Files written:
      challenges/{challenge_id}/.env
      challenges/{challenge_id}/challenge_info.json

[!] Next steps:

    source challenges/{challenge_id}/.env

    cd challenges/{challenge_id}/poc
    forge test --match-test testExploit -vvv

    forge script script/Solve.s.sol \\
      --rpc-url $RPC_URL \\
      --private-key $PRIVATE_KEY \\
      --broadcast -vvvv

    curl $FLAG_URL
""")


if __name__ == "__main__":
    main()