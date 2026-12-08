#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_not() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  FAIL $n"; FAIL=$((FAIL+1)); else echo "  PASS $n"; PASS=$((PASS+1)); fi; }

echo "-- A1 reset 入口存在且默认拒绝"
check "playbooks/reset.yml 存在" test -f playbooks/reset.yml
check "reset.yml 含确认断言" grep -q "reset_confirm" playbooks/reset.yml
check "Makefile 含 reset 目标" grep -q "^reset:" Makefile
check "make reset 无确认参数拒绝" bash -c '! make reset INVENTORY=inventory/hosts.ini >/tmp/opencode/t051_reset.out 2>&1'
check "拒绝信息可见" grep -q "RESET_CONFIRM=yes" /tmp/opencode/t051_reset.out

echo "-- A2 范围/保留约束"
check "reset.yml 使用 reset_scope" grep -q "reset_scope" playbooks/reset.yml
check_not "reset.yml 不删除 /etc/ssh (仅注释可提及)" bash -c "! grep -v '^[[:space:]]*#' playbooks/reset.yml | grep -Fq '/etc/ssh'"
check_not "reset.yml 不删除 /etc/sudoers (仅注释可提及)" bash -c "! grep -v '^[[:space:]]*#' playbooks/reset.yml | grep -Fq '/etc/sudoers'" 
check_not "reset.yml 不删除 ssh_user_ca" grep -q "ssh_user_ca" playbooks/reset.yml

echo ""
echo "T051 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
