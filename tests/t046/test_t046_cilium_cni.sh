#!/usr/bin/env bash
# T046 Cilium 真接管 CNI / 去 bridge 冲突（T037 收口）
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2
pass_count=0; fail=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
check_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }

NODE=playbooks/node.yml
CDEF=roles/cilium/defaults/main.yml
CTMPL=roles/cilium/templates/cilium.yaml.j2

echo "== T046 Cilium CNI 接管 / 去 bridge 冲突 =="

echo "-- A1 node.yml 不再写 bridge CNI（默认 cilium）"
check_not "node.yml 不再无条件 copy 10-bridge.conflist" \
  bash -c "grep -q 'dest:.*10-bridge.conflist' '$NODE' && grep -B5 -A20 'dest:.*10-bridge.conflist' '$NODE' | grep -q 'ansible.builtin.copy'"
check "node.yml 清理/确保不存在 10-bridge.conflist" \
  bash -c "grep -q '10-bridge.conflist' '$NODE' && grep -B3 -A15 '10-bridge.conflist' '$NODE' | grep -qE 'state: absent|absent'"

echo "-- A2 cilium apply 可在 deploy 中生效"
check "cilium_apply 默认 true（或显式启用）" \
  bash -c "grep -qE '^cilium_apply:[[:space:]]*true' '$CDEF' || grep -qE '^cilium_apply:[[:space:]]*true' inventory/group_vars/all/main.yml"

echo "-- A3 Cilium CNI 配置管理启用"
check "cilium config 含 cni-exclusive true" \
  grep -q 'cni-exclusive' "$CTMPL"
check "cilium config 含 write-cni-conf-when-ready 或 cni-conf 相关" \
  bash -c "grep -q 'write-cni-conf-when-ready' '$CTMPL' || grep -q 'cni\.install' '$CTMPL'"

echo "-- A4 不改端口/URL 口径"
check_not "node.yml 未引入 16443/6443 硬编码变更" \
  bash -c "grep -qE 'haproxy_port:[[:space:]]*6443|k8s_apiserver_port:[[:space:]]*16443' '$NODE'"

echo "-- A5 cilium role 保留 kubectl 受管路径" \
  grep -q 'k8s_kubectl_binary' "$CDEF"

echo ""
printf 'T046 结果: %d PASS, %d FAIL\n' "$pass_count" "$fail"
[[ "$fail" -eq 0 ]]
