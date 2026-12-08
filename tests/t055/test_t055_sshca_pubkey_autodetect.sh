#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }

echo "-- A1 ssh-ca 自动发现本地 CA 公钥/支持显式参数"
check_grep "Makefile 支持 SSH_CA_PUBKEY_FILE" Makefile 'SSH_CA_PUBKEY_FILE'
check_grep "Makefile 支持 SSH_CA_KEYGEN" Makefile 'SSH_CA_KEYGEN'
# 行为：显式 pubkey 文件时命令行应带 ssh_ca_pubkey_file
OUT=$(make ssh-ca INVENTORY=inventory/hosts.ini LIMIT=k8s-node-02 ANSIBLE_PLAYBOOK=echo SSH_CA_PUBKEY_FILE=/tmp/fake.pub 2>&1 || true)
CMD=$(echo "$OUT" | grep 'playbooks/ssh-ca.yml' | grep -v '^\[提醒\]' | tail -1 || true)
echo "$CMD" | grep -q 'ssh_ca_pubkey_file=/tmp/fake.pub' && { echo "  PASS ssh-ca 透传 ssh_ca_pubkey_file"; PASS=$((PASS+1)); } || { echo "  FAIL ssh-ca 透传 ssh_ca_pubkey_file"; FAIL=$((FAIL+1)); }
# keygen 模式
OUT2=$(make ssh-ca INVENTORY=inventory/hosts.ini LIMIT=k8s-node-02 ANSIBLE_PLAYBOOK=echo SSH_CA_KEYGEN=true SSH_CA_PUBKEY_FILE= 2>&1 || true)
CMD2=$(echo "$OUT2" | grep 'playbooks/ssh-ca.yml' | grep -v '^\[提醒\]' | tail -1 || true)
echo "$CMD2" | grep -q 'ssh_ca_keygen=true' && { echo "  PASS ssh-ca 透传 ssh_ca_keygen"; PASS=$((PASS+1)); } || { echo "  FAIL ssh-ca 透传 ssh_ca_keygen"; FAIL=$((FAIL+1)); }

echo "-- A2 提醒"
check_grep "提醒缺 pubkey 时的用法" Makefile 'ssh_ca_pubkey_file|SSH_CA_PUBKEY_FILE|SSH_CA_KEYGEN'

echo ""
echo "T055 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
