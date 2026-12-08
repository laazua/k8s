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

echo "-- A2 add-node 消歧提醒 + NODE 守卫（行为）"
check_grep "Makefile 有 add-node 目标" Makefile '^add-node:'
# 行为牙齿：无 NODE 必须失败（防守卫被删后误对空 -l 执行）
if make add-node INVENTORY=inventory/hosts.ini ANSIBLE_PLAYBOOK=echo >/tmp/opencode/t053_nonode.out 2>&1; then
  echo "  FAIL add-node 无 NODE 必须失败"; FAIL=$((FAIL+1))
else
  echo "  PASS add-node 无 NODE 必须失败"; PASS=$((PASS+1))
fi
check_grep "无 NODE 时打印用法" /tmp/opencode/t053_nonode.out 'NODE='
check_grep "提醒外部主机 kubectl/VIP 前置" Makefile '长期外部主机'
check_grep "提醒不是 add-node 前置" Makefile '不是.*注册新 worker|不是.*add-node'
check_grep "提醒 add-node 自动处理节点侧" Makefile '自动处理.*节点侧|节点侧.*自动'
check_grep "提醒含 ip route replace 示例" Makefile 'ip route replace .*k8s_vip'
check_grep "提醒含 admin.conf" Makefile 'admin.conf'

echo "-- A3 安全提醒"
check_grep "ssh-ca 目标存在" Makefile '^ssh-ca:'
check_grep "ssh-ca 提醒私钥不入库" Makefile '私钥.*不入库|CA 私钥不'
check_grep "ssh-cert-renew 目标存在" Makefile '^ssh-cert-renew:'
if make ssh-cert-renew >/tmp/opencode/t053_nocert.out 2>&1; then
  echo "  FAIL ssh-cert-renew 无参必须失败"; FAIL=$((FAIL+1))
else
  echo "  PASS ssh-cert-renew 无参必须失败"; PASS=$((PASS+1))
fi
check_grep "pki-renew 目标存在" Makefile '^pki-renew:'
check_grep "pki-renew 提醒滚动重启" Makefile '滚动重启'
check_grep "pki-renew 提醒 SAN/强制重签" Makefile 'PKI_FORCE_REGEN|强制重签'

echo "-- A4 薄封装（命令行锚定）"
check_grep "ssh-ca 调用 playbooks/ssh-ca.yml（recipe）" Makefile '^[[:space:]]+.*playbooks/ssh-ca\.yml'
check_grep "add-node 调用 playbooks/add-node.yml（recipe）" Makefile '^[[:space:]]+.*playbooks/add-node\.yml'
check_grep "pki-renew 调用 --tags pki（recipe）" Makefile '^[[:space:]]+\$\(ANSIBLE_PLAYBOOK\).*playbooks/site\.yml.*--tags[[:space:]]+pki'

echo ""
echo "T053 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
