#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"; cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_not() { local n="$1" f="$2" p="$3"; if grep -qE "$p" "$f"; then echo "  FAIL $n"; FAIL=$((FAIL+1)); else echo "  PASS $n"; PASS=$((PASS+1)); fi; }

echo "-- A1 README Makefile 用法"
check_grep "README 含 make ssh-ca BOOTSTRAP=root" README.md 'make ssh-ca.*BOOTSTRAP=root'
check_grep "README 含 LIMIT 示例" README.md 'LIMIT='
check_grep "README 含 make deploy" README.md 'make deploy'
check_grep "README 含 make add-node" README.md 'make add-node'
check_grep "README 含 make pki-renew" README.md 'make pki-renew'
check_grep "README 含 make pki-check" README.md 'make pki-check'
check_grep "README 含 make reset" README.md 'make reset'
check_grep "README 含 ssh-cert-renew" README.md 'ssh-cert-renew'

echo "-- A2 README 精简 + 链接"
check_grep "README 链接 docs/usage.md" README.md 'docs/usage.md|usage.md'
check_not "README 不再内嵌长架构图" README.md '┌────────────────────── 控制面'
check_not "README 不再内嵌详细状态命令段" README.md 'ETCDCTL_API=3 /usr/local/bin/etcdctl'

echo "-- A3 usage 保留细节"
check_grep "usage 保留外部主机 kubectl 章节" docs/usage.md '外部主机通过 k8s_vip 使用 kubectl'
check_grep "usage 保留 add-node 消歧语义" docs/usage.md '不新增自动 `ip route replace` 给外部主机|本仓库不对外部主机自动执行 `ip route replace`'
check_grep "usage 含 BOOTSTRAP=root 示例" docs/usage.md 'BOOTSTRAP=root'

echo ""
echo "T057 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
