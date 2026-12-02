#!/usr/bin/env bash
# =============================================================================
#  T033 K8s 证书有效期与续签收口 · 静态+沙箱验收脚本（TDD 先红后绿）
#  用法: tests/t033/test_t033.sh
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

for a in "$@"; do
  case "$a" in
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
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

echo "== T033 K8s 证书有效期与续签收口 =="

# ---------------------------------------------------------------------------
echo "-- A1 检查入口存在且可执行/可解析"
# ---------------------------------------------------------------------------
check "A1 scripts/pki_cert_check.sh 存在" bash -c "[[ -f scripts/pki_cert_check.sh ]]"
check "A1 scripts/pki_cert_check.sh 可执行" bash -c "[[ -x scripts/pki_cert_check.sh ]]"
check "A1 scripts/pki_cert_check.sh bash -n rc=0" bash -c "bash -n scripts/pki_cert_check.sh"
check "A1 --help 含 --dir/--warn-days" bash -c "scripts/pki_cert_check.sh --help 2>&1 | grep -q -- '--dir' && scripts/pki_cert_check.sh --help 2>&1 | grep -q -- '--warn-days'"

# ---------------------------------------------------------------------------
echo "-- A2 检查语义（扫描 *.crt + openssl -checkend + 状态输出）"
# ---------------------------------------------------------------------------
check "A2 支持 --dir/--warn-days 参数" bash -c "grep -q -- '--dir' scripts/pki_cert_check.sh && grep -q -- '--warn-days' scripts/pki_cert_check.sh"
check "A2 递归扫描 *.crt" grep -qF -- "-name '*.crt'" scripts/pki_cert_check.sh
check "A2 使用 openssl x509 -checkend" bash -c "grep -q 'openssl x509' scripts/pki_cert_check.sh && grep -q -- '-checkend' scripts/pki_cert_check.sh"
check "A2 输出 OK/WARN/EXPIRED/INVALID 状态" bash -c "grep -q 'OK' scripts/pki_cert_check.sh && grep -q 'WARN' scripts/pki_cert_check.sh && grep -q 'EXPIRED' scripts/pki_cert_check.sh && grep -q 'INVALID' scripts/pki_cert_check.sh"

# ---------------------------------------------------------------------------
echo "-- A3 沙箱真实证书验签"
# ---------------------------------------------------------------------------
SB="$(mktemp -d /tmp/opencode/t033.XXXXXX)" || { echo "mktemp 失败" >&2; exit 2; }
trap 'rm -rf "$SB"' EXIT
mkdir -p "$SB/ok" "$SB/warn" "$SB/invalid" "$SB/none"

if command -v openssl >/dev/null 2>&1; then
  openssl req -x509 -newkey rsa:2048 -nodes -keyout "$SB/ok.key" -out "$SB/ok/ca.crt" -days 365 -subj "/CN=t033-ok" >/dev/null 2>&1
  openssl req -x509 -newkey rsa:2048 -nodes -keyout "$SB/warn.key" -out "$SB/warn/leaf.crt" -days 1 -subj "/CN=t033-warn" >/dev/null 2>&1
  echo "not a certificate" > "$SB/invalid/bad.crt"

  scripts/pki_cert_check.sh --dir "$SB/ok" --warn-days 30 >"$SB/ok.out" 2>&1; echo $? >"$SB/ok.rc"
  scripts/pki_cert_check.sh --dir "$SB/warn" --warn-days 30 >"$SB/warn.out" 2>&1; echo $? >"$SB/warn.rc"
  scripts/pki_cert_check.sh --dir "$SB/invalid" --warn-days 30 >"$SB/invalid.out" 2>&1; echo $? >"$SB/invalid.rc"
  scripts/pki_cert_check.sh --dir "$SB/missing" --warn-days 30 >"$SB/missing.out" 2>&1; echo $? >"$SB/missing.rc"
  scripts/pki_cert_check.sh --dir "$SB/none" --warn-days 30 >"$SB/none.out" 2>&1; echo $? >"$SB/none.rc"
  scripts/pki_cert_check.sh --dir "$SB/ok" --warn-days abc >"$SB/badarg.out" 2>&1; echo $? >"$SB/badarg.rc"

  check "A3 365d 证书 rc=0" bash -c "[[ \$(cat '$SB/ok.rc') -eq 0 ]]"
  check "A3 365d 证书输出 OK" grep -qE '^OK' "$SB/ok.out"
  check "A3 1d 证书 rc=1" bash -c "[[ \$(cat '$SB/warn.rc') -eq 1 ]]"
  check "A3 1d 证书输出 WARN" grep -qE '^WARN' "$SB/warn.out"
  check "A3 非法证书 rc=1" bash -c "[[ \$(cat '$SB/invalid.rc') -eq 1 ]]"
  check "A3 非法证书输出 INVALID" grep -qE '^INVALID' "$SB/invalid.out"
  check "A3 缺目录 rc=2" bash -c "[[ \$(cat '$SB/missing.rc') -eq 2 ]]"
  check "A3 缺目录给出诊断" grep -qE '证书目录不存在|ERROR' "$SB/missing.out"
  check "A3 空目录 rc=2" bash -c "[[ \$(cat '$SB/none.rc') -eq 2 ]]"
  check "A3 --warn-days 非数字 rc=2" bash -c "[[ \$(cat '$SB/badarg.rc') -eq 2 ]]"
else
  skip_count=$((skip_count + 1)); printf '  \033[33mSKIP\033[0m A3 openssl 不可用\n'
fi

# ---------------------------------------------------------------------------
echo "-- A4 文档：有效期 / 续期窗口"
# ---------------------------------------------------------------------------
check "A4 docs 含 CA/leaf 3650 天" bash -c "grep -q '3650' docs/usage.md"
check "A4 docs 含 pki_renew_before_seconds" bash -c "grep -q 'pki_renew_before_seconds' docs/usage.md"
check "A4 docs 含续期窗口 2592000 或 30 天" bash -c "grep -qE '2592000|30 ?天' docs/usage.md"
check "A4 docs 说明 ServiceAccount 无有效期" bash -c "grep -q 'ServiceAccount' docs/usage.md && grep -q '无有效期' docs/usage.md"

# ---------------------------------------------------------------------------
echo "-- A5 文档：续签流程与边界"
# ---------------------------------------------------------------------------
check "A5 docs 含 pki_force_regen" bash -c "grep -q 'pki_force_regen' docs/usage.md"
check "A5 docs 含 SAN 变化说明" bash -c "grep -q 'SAN' docs/usage.md"
check "A5 docs 含续签/重签说明" bash -c "grep -qE '续签|重签' docs/usage.md"
check "A5 docs 含 converge/--tags pki 入口" bash -c "grep -qE 'converge|--tags pki' docs/usage.md"
check "A5 docs 引用检查脚本" bash -c "grep -q 'scripts/pki_cert_check.sh' docs/usage.md"

# ---------------------------------------------------------------------------
echo "-- A6 文档：续签后组件重启约定"
# ---------------------------------------------------------------------------
check "A6 docs 含 systemctl restart" bash -c "grep -q 'systemctl restart' docs/usage.md"
check "A6 docs 含 kube-apiserver" bash -c "grep -q 'kube-apiserver' docs/usage.md"
check "A6 docs 含 etcd" bash -c "grep -q 'etcd' docs/usage.md"
check "A6 docs 含 kubelet" bash -c "grep -q 'kubelet' docs/usage.md"
check "A6 docs 含 kube-proxy" bash -c "grep -q 'kube-proxy' docs/usage.md"
check "A6 docs 含滚动/维护窗口说明" bash -c "grep -qE '滚动|维护窗口' docs/usage.md"

# ---------------------------------------------------------------------------
echo "-- A7 不泄露私钥 / Makefile 入口"
# ---------------------------------------------------------------------------
check "A7 脚本/文档/测试无私钥块" bash -c "! grep -rlE 'BEGIN (OPENSSH|RSA|EC|DSA|PRIVATE) PRIVATE KEY' scripts/pki_cert_check.sh docs/usage.md tests/t033/ 2>/dev/null | grep -q ."
check "A7 Makefile 提供 pki-check 目标" bash -c "grep -q '^pki-check:' Makefile"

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
