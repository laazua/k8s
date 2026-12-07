#!/usr/bin/env bash
# =============================================================================
# T044 master+node VIP 路由覆盖（含 control-plane 路径）
#   断言：control-plane.yml pre_tasks 含 VIP route get/replace（与 node/add-node 同口径）；
#         幂等/可配置（k8s_vip/k8s_vip_interface/ens192默认）；不改端口口径。
#   牙齿：删 control-plane 路由任务会变红。
# 用法: tests/control-plane/test_t044_vip_route.sh
# =============================================================================
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2

pass_count=0
fail=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
check_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }

CP=playbooks/control-plane.yml
NODE=playbooks/node.yml
ADD=roles/add-node/tasks/vip-route.yml

echo "== T044 VIP 路由覆盖（含 control-plane）=="

echo "-- A1 control-plane pre_tasks 有 VIP 路由读取"
check "control-plane.yml 存在" test -f "$CP"
check "control-plane 有 ip route get k8s_vip" \
  grep -q 'ip route get {{ k8s_vip }}' "$CP"
check "control-plane route get register 变量" \
  bash -c "awk '/读取 API VIP 当前路由/{found=1} found && /register:/{print; exit}' '$CP' | grep -qE 'register:'"
check "control-plane route get changed_when false" \
  bash -c "awk '/读取 API VIP 当前路由/{found=1} found && /tags:/{print; exit} found{print}' '$CP' | grep -q 'changed_when: false'"
check "control-plane route get failed_when false" \
  bash -c "awk '/读取 API VIP 当前路由/{found=1} found && /tags:/{print; exit} found{print}' '$CP' | grep -q 'failed_when: false'"
check "control-plane route get gated by k8s_vip 非空" \
  bash -c "awk '/读取 API VIP 当前路由/{found=1} found && /tags:/{print; exit} found{print}' '$CP' | grep -q \"k8s_vip | default('') | length > 0\""

echo "-- A2 control-plane pre_tasks 有 VIP 路由替换"
check "control-plane 有 ip route replace /32 dev" \
  grep -q "ip route replace {{ k8s_vip }}/32 dev {{ k8s_vip_interface | default('ens192') }}" "$CP"
check "replace 仅在 via 网关路由时触发" \
  bash -c "awk '/API VIP 被网关路由时改走本地接口/{found=1} found && /tags:/{print; exit} found{print}' '$CP' | grep -Fq \"' via ' in\""
check "replace gated by k8s_vip 非空" \
  bash -c "awk '/API VIP 被网关路由时改走本地接口/{found=1} found && /tags:/{print; exit} found{print}' '$CP' | grep -q \"k8s_vip | default('') | length > 0\""

echo "-- A3 幂等/安全"
check "replace 有 not ansible_check_mode 守卫" \
  bash -c "awk '/API VIP 被网关路由时改走本地接口/{found=1} found && /tags:/{print; exit} found{print}' '$CP' | grep -q 'not ansible_check_mode'"
check "route get 有 check_mode false（check 模式仍可判定）" \
  bash -c "awk '/读取 API VIP 当前路由/{found=1} found && /tags:/{print; exit} found{print}' '$CP' | grep -q 'check_mode: false'"

echo "-- A4 放置在 pre_tasks（kubelet/roles 前）"
# pre_tasks 出现在 roles 之前，且 VIP route 出现在 pre_tasks 区段
check "VIP route 任务在 roles: 之前" \
  bash -c "route_line=\$(grep -n '读取 API VIP 当前路由' '$CP' | head -1 | cut -d: -f1); roles_line=\$(grep -n '^  roles:' '$CP' | head -1 | cut -d: -f1); [ -n \"\$route_line\" ] && [ -n \"\$roles_line\" ] && [ \"\$route_line\" -lt \"\$roles_line\" ]"

echo "-- A5 不改端口/URL 口径"
check_not "control-plane 未改 apiserver 端口" \
  bash -c "grep -qE 'k8s_apiserver_port:[[:space:]]*16443|haproxy_port:[[:space:]]*6443' '$CP'"
check "node.yml 仍保留 VIP route（回归）" \
  grep -q 'ip route get {{ k8s_vip }}' "$NODE"
check "add-node vip-route 仍存在（回归）" \
  grep -q 'ip route replace {{ k8s_vip }}/32 dev {{ k8s_vip_interface | default(.ens192.) }}' "$ADD"

echo "-- A6 可配置接口名（默认 ens192）"
check "control-plane 使用 k8s_vip_interface 默认 ens192" \
  grep -q "k8s_vip_interface | default('ens192')" "$CP"

echo ""
printf 'T044 结果: %d PASS, %d FAIL\n' "$pass_count" "$fail"
[[ "$fail" -eq 0 ]]
