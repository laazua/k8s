#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
echo "-- A1 BOOTSTRAP=root"
OUT=$(make ssh-ca INVENTORY=inventory/hosts.ini LIMIT=k8s-node-02 BOOTSTRAP=root ANSIBLE_PLAYBOOK=echo 2>&1 || true)
CMD=$(echo "$OUT" | grep 'playbooks/ssh-ca.yml' | grep -v '^\[提醒\]' | tail -1 || true)
echo "$CMD" | grep -q -- "-l k8s-node-02" && { echo "  PASS 含 LIMIT"; PASS=$((PASS+1)); } || { echo "  FAIL 含 LIMIT"; FAIL=$((FAIL+1)); }
echo "$CMD" | grep -q "ansible_user=root" && { echo "  PASS 含 ansible_user=root"; PASS=$((PASS+1)); } || { echo "  FAIL 含 ansible_user=root"; FAIL=$((FAIL+1)); }
echo "$CMD" | grep -q -- "--ask-pass" && { echo "  PASS 含 --ask-pass"; PASS=$((PASS+1)); } || { echo "  FAIL 含 --ask-pass"; FAIL=$((FAIL+1)); }
# 默认不带 BOOTSTRAP 不应强加 root/ask-pass
OUT2=$(make ssh-ca INVENTORY=inventory/hosts.ini LIMIT=k8s-node-02 ANSIBLE_PLAYBOOK=echo 2>&1 || true)
CMD2=$(echo "$OUT2" | grep 'playbooks/ssh-ca.yml' | grep -v '^\[提醒\]' | tail -1 || true)
echo "$CMD2" | grep -q -- "--ask-pass" && { echo "  FAIL 默认不应含 --ask-pass"; FAIL=$((FAIL+1)); } || { echo "  PASS 默认不含 --ask-pass"; PASS=$((PASS+1)); }
echo "-- A2 提醒"
check_grep "提醒 BOOTSTRAP=root" Makefile 'BOOTSTRAP=root'
echo ""
echo "T056 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
