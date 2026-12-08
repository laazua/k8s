#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }

echo "-- A1 help 暴露入口"
HELP=$(make help 2>&1)
for t in ssh-ca ssh-cert-renew deploy add-node pki-check pki-renew; do
  if echo "$HELP" | grep -q "$t"; then echo "  PASS help 含 $t"; PASS=$((PASS+1)); else echo "  FAIL help 含 $t"; FAIL=$((FAIL+1)); fi
done

echo "-- A2 add-node 消歧提醒"
check_grep "Makefile 有 add-node 目标" Makefile '^add-node:'
check_grep "add-node 要求 NODE" Makefile 'NODE'
check_grep "提醒外部主机 kubectl/VIP 前置" Makefile '长期外部主机'
check_grep "提醒不是 add-node 前置" Makefile '不是.*注册新 worker|不是.*add-node'
check_grep "提醒 add-node 自动处理节点侧" Makefile '自动处理.*节点侧|节点侧.*自动'

echo "-- A3 安全提醒"
check_grep "ssh-ca 目标存在" Makefile '^ssh-ca:'
check_grep "ssh-ca 提醒私钥不入库" Makefile '私钥.*不入库|CA 私钥不'
check_grep "ssh-cert-renew 目标存在" Makefile '^ssh-cert-renew:'
check_grep "pki-renew 目标存在" Makefile '^pki-renew:'
check_grep "pki-renew 提醒滚动重启" Makefile '滚动重启'
check_grep "pki-renew 提醒 SAN/强制重签" Makefile 'PKI_FORCE_REGEN|强制重签'

echo "-- A4 薄封装"
check_grep "ssh-ca 调用 playbooks/ssh-ca.yml" Makefile 'playbooks/ssh-ca.yml'
check_grep "add-node 调用 playbooks/add-node.yml" Makefile 'playbooks/add-node.yml'
check_grep "pki-renew 调用 tags pki" Makefile 'tags[[:space:]]+pki'

echo ""
echo "T053 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
