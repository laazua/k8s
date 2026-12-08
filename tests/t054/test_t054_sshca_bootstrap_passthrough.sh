#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }

echo "-- A1 LIMIT/EXTRA 透传"
check_grep "Makefile ssh-ca 支持 LIMIT" Makefile 'LIMIT'
check_grep "Makefile ssh-ca 支持 EXTRA" Makefile 'EXTRA'
# 行为：用 ANSIBLE_PLAYBOOK=echo 观察命令行包含 -l 与 --ask-pass
OUT=$(make ssh-ca INVENTORY=inventory/hosts.ini LIMIT=k8s-node-02 EXTRA='-e ansible_user=root --ask-pass' ANSIBLE_PLAYBOOK=echo 2>&1 || true)
echo "$OUT" | grep -q -- "-l k8s-node-02" && { echo "  PASS ssh-ca 透传 LIMIT(-l)"; PASS=$((PASS+1)); } || { echo "  FAIL ssh-ca 透传 LIMIT(-l)"; FAIL=$((FAIL+1)); }
echo "$OUT" | grep -q -- "--ask-pass" && { echo "  PASS ssh-ca 透传 EXTRA(--ask-pass)"; PASS=$((PASS+1)); } || { echo "  FAIL ssh-ca 透传 EXTRA(--ask-pass)"; FAIL=$((FAIL+1)); }
echo "$OUT" | grep -q "ansible_user=root" && { echo "  PASS ssh-ca 透传 EXTRA(ansible_user=root)"; PASS=$((PASS+1)); } || { echo "  FAIL ssh-ca 透传 EXTRA(ansible_user=root)"; FAIL=$((FAIL+1)); }

echo "-- A2 首次引导提醒"
check_grep "提醒首次引导示例" Makefile '首次引导.*LIMIT|LIMIT.*首次引导|--ask-pass'
check_grep "提醒密码不入库" Makefile '密码不入库|不记录明文密码|不入库'

echo "-- A3 无明文密码变量/薄封装"
check_grep "ssh-ca recipe 调用 ssh-ca.yml" Makefile '^[[:space:]]+.*playbooks/ssh-ca\.yml'
# 不应引入 PASSWORD 变量
if grep -qE 'SSH_PASSWORD|ROOT_PASSWORD|ansible_password[[:space:]]*:=' Makefile; then
  echo "  FAIL Makefile 不应定义密码变量"; FAIL=$((FAIL+1))
else
  echo "  PASS Makefile 不定义密码变量"; PASS=$((PASS+1))
fi

echo ""
echo "T054 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
