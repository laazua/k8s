#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }

echo "-- A1 LIMIT/EXTRA 透传（锚定实际命令行，非提醒 echo）"
check_grep "Makefile ssh-ca 支持 LIMIT" Makefile 'LIMIT'
check_grep "Makefile ssh-ca 支持 EXTRA" Makefile 'EXTRA'
# 行为：用 ANSIBLE_PLAYBOOK=echo 观察实际展开的命令行（含 playbooks/ssh-ca.yml 的行）
OUT=$(make ssh-ca INVENTORY=inventory/hosts.ini LIMIT=k8s-node-02 EXTRA='-e ansible_user=root --ask-pass' ANSIBLE_PLAYBOOK=echo 2>&1 || true)
CMD=$(echo "$OUT" | grep 'playbooks/ssh-ca.yml' | grep -v '^\[提醒\]' | tail -1 || true)
echo "$CMD" | grep -q -- "-l k8s-node-02" && { echo "  PASS ssh-ca 命令行透传 LIMIT(-l)"; PASS=$((PASS+1)); } || { echo "  FAIL ssh-ca 命令行透传 LIMIT(-l)"; FAIL=$((FAIL+1)); }
echo "$CMD" | grep -q -- "--ask-pass" && { echo "  PASS ssh-ca 命令行透传 EXTRA(--ask-pass)"; PASS=$((PASS+1)); } || { echo "  FAIL ssh-ca 命令行透传 EXTRA(--ask-pass)"; FAIL=$((FAIL+1)); }
echo "$CMD" | grep -q "ansible_user=root" && { echo "  PASS ssh-ca 命令行透传 EXTRA(ansible_user=root)"; PASS=$((PASS+1)); } || { echo "  FAIL ssh-ca 命令行透传 EXTRA(ansible_user=root)"; FAIL=$((FAIL+1)); }

echo "-- A2 首次引导提醒"
check_grep "提醒首次引导示例(含 --ask-pass)" Makefile '首次引导.*--ask-pass|--ask-pass.*首次引导'
check_grep "提醒密码不入库(ssh-ca 场景)" Makefile '密码不入库|密码仅通过.*不写入|不记录明文密码'

echo "-- A3 无明文密码变量/薄封装"
check_grep "ssh-ca recipe 调用 ssh-ca.yml" Makefile '^[[:space:]]+.*playbooks/ssh-ca\.yml'
if grep -qE 'SSH_PASSWORD|ROOT_PASSWORD|ansible_password[[:space:]]*:=' Makefile; then
  echo "  FAIL Makefile 不应定义密码变量"; FAIL=$((FAIL+1))
else
  echo "  PASS Makefile 不定义密码变量"; PASS=$((PASS+1))
fi

echo ""
echo "T054 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
