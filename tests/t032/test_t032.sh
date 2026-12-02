#!/usr/bin/env bash
# =============================================================================
#  T032 SSH 用户证书签发/续签受控流程 · 静态+沙箱验收脚本（TDD 先红后绿）
#  用法: tests/t032/test_t032.sh
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

for a in "$@"; do
  case "$a" in
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "未知参数: $a" >&2; exit 2 ;;
  esac
done

pass_count=0
fail=0
skip_count=0
ok()   { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi
}

echo "== T032 SSH 用户证书签发/续签受控流程 =="

# ---------------------------------------------------------------------------
echo "-- A1 受控入口存在且可执行/可解析"
# ---------------------------------------------------------------------------
check "A1 scripts/ssh_user_cert.sh 存在" bash -c "[[ -f scripts/ssh_user_cert.sh ]]"
check "A1 scripts/ssh_user_cert.sh 可执行" bash -c "[[ -x scripts/ssh_user_cert.sh ]]"
check "A1 scripts/ssh_user_cert.sh bash -n rc=0" bash -c "bash -n scripts/ssh_user_cert.sh"
check "A1 脚本支持 --help 或用法输出" bash -c "bash scripts/ssh_user_cert.sh --help >/dev/null 2>&1 || bash scripts/ssh_user_cert.sh -h >/dev/null 2>&1 || (bash scripts/ssh_user_cert.sh 2>&1 | grep -qE '(用法|Usage|--ca-key)')"

# ---------------------------------------------------------------------------
echo "-- A2 默认有效期 +8h / 调用 ssh-keygen -s / 含 -V -I -n"
# ---------------------------------------------------------------------------
check "A2 脚本含默认有效期 +8h" bash -c "grep -qE '\+8h' scripts/ssh_user_cert.sh"
check "A2 脚本调用 ssh-keygen -s" bash -c "grep -qE 'ssh-keygen .* -s|ssh-keygen -s' scripts/ssh_user_cert.sh"
check "A2 脚本在 ssh-keygen 调用中传入 -V \$VALIDITY（牙齿）" bash -c "grep -qF ' -V \"\$VALIDITY\"' scripts/ssh_user_cert.sh"
check "A2 脚本含 -I 参数（identity）" bash -c "grep -qE '\-I' scripts/ssh_user_cert.sh"
check "A2 脚本含 -n 参数（principals）" bash -c "grep -qE '\-n' scripts/ssh_user_cert.sh"

# ---------------------------------------------------------------------------
echo "-- A3 fail fast 语义（静态锚点）"
# ---------------------------------------------------------------------------
check "A3 脚本检查 ssh-keygen 可用" bash -c "grep -qE 'command -v ssh-keygen|which ssh-keygen' scripts/ssh_user_cert.sh"
check "A3 脚本检查 CA 私钥文件存在" bash -c "grep -qE 'CA 私钥|ca-key' scripts/ssh_user_cert.sh && grep -qE '\[\[ ! -f|\[\[ -f .*CA_KEY.*\]\] \|\|' scripts/ssh_user_cert.sh"
check "A3 脚本检查用户公钥文件存在" bash -c "grep -qE 'pubkey|公钥' scripts/ssh_user_cert.sh"
check "A3 脚本有缺输入/必填校验（exit 非0）" bash -c "grep -qE 'exit [1-9]' scripts/ssh_user_cert.sh"

# ---------------------------------------------------------------------------
echo "-- A5 沙箱真实签发验签（临时 CA）"
# ---------------------------------------------------------------------------
SB_DIR="$(mktemp -d /tmp/opencode/t032_sb.XXXXXX)"
CA_KEY="$SB_DIR/ca"
USER_PUB="$SB_DIR/user.pub"
CERT_OUT="$SB_DIR/user-cert.pub"
cleanup() { rm -rf "$SB_DIR" 2>/dev/null || true; }
trap cleanup EXIT

if ! command -v ssh-keygen >/dev/null 2>&1; then
  bad "A5 ssh-keygen 不可用，跳过沙箱测试"
  skip_count=$((skip_count + 7))
else
  ssh-keygen -t ed25519 -f "$CA_KEY" -N "" -C "t032-test-ca" >/dev/null 2>&1 || true
  ssh-keygen -t ed25519 -f "$SB_DIR/user" -N "" -C "t032-test-user" >/dev/null 2>&1 || true

  if [[ ! -f "$CA_KEY" || ! -f "$USER_PUB" ]]; then
    bad "A5 沙箱密钥生成失败"
    skip_count=$((skip_count + 7))
  else
    if bash scripts/ssh_user_cert.sh --ca-key "$CA_KEY" --pubkey "$USER_PUB" --principals "tuser" --identity "t032-test-id" --validity "+8h" --out "$CERT_OUT" >/tmp/opencode/t032_sign1.log 2>&1; then
      ok "A5 首次签发 rc=0"
    else
      bad "A5 首次签发 rc!=0（见 /tmp/opencode/t032_sign1.log）"
    fi

    check "A5 证书文件存在" bash -c "[[ -f '$CERT_OUT' ]]"

    if [[ -f "$CERT_OUT" ]]; then
      mode=$(stat -c '%a' "$CERT_OUT" 2>/dev/null || echo "bad")
      if [[ "$mode" == "600" ]]; then ok "A5 证书权限 0600"; else bad "A5 证书权限 0600（实际 $mode）"; fi
    else
      skip_count=$((skip_count + 1))
    fi

    if [[ -f "$CERT_OUT" ]]; then
      LOUT=$(ssh-keygen -L -f "$CERT_OUT" 2>&1 || true)
      echo "$LOUT" > /tmp/opencode/t032_sshkeygenL.log
      if echo "$LOUT" | grep -q "tuser"; then ok "A5 ssh-keygen -L 含 principals tuser"; else bad "A5 ssh-keygen -L 含 principals tuser"; fi
      if echo "$LOUT" | grep -q "t032-test-id"; then ok "A5 ssh-keygen -L 含 identity t032-test-id"; else bad "A5 ssh-keygen -L 含 identity t032-test-id"; fi
      if echo "$LOUT" | grep -qiE 'Valid|valid'; then ok "A5 ssh-keygen -L 含有效期信息"; else bad "A5 ssh-keygen -L 含有效期信息"; fi
    else
      skip_count=$((skip_count + 3))
    fi

    if bash scripts/ssh_user_cert.sh --ca-key "$CA_KEY" --pubkey "$USER_PUB" --principals "tuser" --identity "t032-test-id" --validity "+8h" --out "$CERT_OUT" >/tmp/opencode/t032_sign2.log 2>&1; then
      ok "A6 重签覆盖 rc=0"
    else
      bad "A6 重签覆盖 rc!=0（见 /tmp/opencode/t032_sign2.log）"
    fi
  fi
fi

# ---------------------------------------------------------------------------
echo "-- A3 fail fast 实际调用"
# ---------------------------------------------------------------------------
if command -v ssh-keygen >/dev/null 2>&1; then
  if bash scripts/ssh_user_cert.sh >/tmp/opencode/t032_fail_noparams.log 2>&1; then
    bad "A3 缺参应失败"
  else
    ok "A3 缺参应失败"
  fi
  if bash scripts/ssh_user_cert.sh --ca-key /nonexist/ca --pubkey /nonexist/u.pub --principals p --identity i >/tmp/opencode/t032_fail_noca.log 2>&1; then
    bad "A3 CA不存在应失败"
  else
    ok "A3 CA不存在应失败"
  fi
  # 用户公钥不存在（用存在的CA）
  if [[ -f "${CA_KEY:-}" ]]; then
    if bash scripts/ssh_user_cert.sh --ca-key "$CA_KEY" --pubkey /nonexist/u.pub --principals p --identity i >/tmp/opencode/t032_fail_nopub.log 2>&1; then
      bad "A3 公钥不存在应失败"
    else
      ok "A3 公钥不存在应失败"
    fi
  else
    skip_count=$((skip_count + 1))
  fi
  # 缺 principals（必填 fail-fast；用真实临时文件避免其他 fail-fast 掩盖）
  TMP_CA="$(mktemp /tmp/opencode/t032_ff_ca.XXXXXX)"
  TMP_PK="$(mktemp /tmp/opencode/t032_ff_pk.XXXXXX)"
  cp "${CA_KEY:-/dev/null}" "$TMP_CA" 2>/dev/null || true
  cp "${USER_PUB:-/dev/null}" "$TMP_PK" 2>/dev/null || true
  if [[ -s "$TMP_CA" && -s "$TMP_PK" ]]; then
    if bash scripts/ssh_user_cert.sh --ca-key "$TMP_CA" --pubkey "$TMP_PK" --identity i >/tmp/opencode/t032_fail_noprincipals.log 2>&1; then
      bad "A3 缺principals应失败"
    else
      if grep -qE 'principals|--principals' /tmp/opencode/t032_fail_noprincipals.log; then
        ok "A3 缺principals应失败（含诊断）"
      else
        bad "A3 缺principals应失败但缺诊断"
      fi
    fi
    if bash scripts/ssh_user_cert.sh --ca-key "$TMP_CA" --pubkey "$TMP_PK" --principals p >/tmp/opencode/t032_fail_noid.log 2>&1; then
      bad "A3 缺identity应失败"
    else
      if grep -qE 'identity|--identity' /tmp/opencode/t032_fail_noid.log; then
        ok "A3 缺identity应失败（含诊断）"
      else
        bad "A3 缺identity应失败但缺诊断"
      fi
    fi
  else
    skip_count=$((skip_count + 2))
  fi
  rm -f "$TMP_CA" "$TMP_PK"
else
  skip_count=$((skip_count + 3))
fi

# ---------------------------------------------------------------------------
echo "-- A7 文档与安全"
# ---------------------------------------------------------------------------
check "A7 docs/usage.md 含 SSH 用户证书/签发 关键字" bash -c "grep -qE 'ssh_user_cert|用户证书签发|SSH 用户证书' docs/usage.md"
check "A7 docs/usage.md 含续签/重签 关键字" bash -c "grep -qE '续签|重签' docs/usage.md"
check "A7 docs/usage.md 含 CA 私钥不入库 提示" bash -c "grep -qE 'CA 私钥.*不入库|不入库.*CA 私钥|私钥.*不入库' docs/usage.md"
check "A7 docs/usage.md 含轮换约定" bash -c "grep -qE '轮换' docs/usage.md"
check "A7 仓库无私钥（scripts/tests/t032）" bash -c "! grep -rlE 'BEGIN (OPENSSH|RSA|EC|DSA) PRIVATE KEY' scripts/ tests/t032/ 2>/dev/null | grep -q ."

# ---------------------------------------------------------------------------
echo "-- A8 牙齿锚点（破坏性变异应被静态/沙箱判红）"
# ---------------------------------------------------------------------------
check "A8 牙齿: 脚本含 +8h 默认" bash -c "grep -qE '\+8h' scripts/ssh_user_cert.sh"
check "A8 牙齿: 脚本含 CA不存在 fail-fast 路径" bash -c "grep -qE 'CA 私钥|ca-key' scripts/ssh_user_cert.sh && grep -qE 'exit [1-9]' scripts/ssh_user_cert.sh"
check "A8 牙齿: 脚本强制 chmod 600" bash -c "grep -qE 'chmod 0?600' scripts/ssh_user_cert.sh"

# ---------------------------------------------------------------------------
echo "-- A9 回归门禁"
# ---------------------------------------------------------------------------
check "A9 make lint rc=0" bash -c "make lint >/dev/null 2>&1"
check "A9 tests/skeleton/test_skeleton.sh rc=0" \
  bash -c "tests/skeleton/test_skeleton.sh >/dev/null 2>&1"
check "A9 full_flow --static-only rc=0" \
  bash -c "bash tests/e2e/full_flow.sh --static-only >/dev/null 2>&1"
check "A9 make syntax INVENTORY=inventory/hosts.ini rc=0" \
  bash -c "make syntax INVENTORY=inventory/hosts.ini >/dev/null 2>&1"
check "A9 gen_vars_doc --check rc=0" \
  bash -c "python3 scripts/gen_vars_doc.py --check >/dev/null 2>&1"

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
