#!/usr/bin/env bash
# =============================================================================
# T041 PKI 首次部署 reload 守卫（bugfix，fresh deploy blocker）
#   断言：cluster_target.yml 对 kube-apiserver/kubelet reload 仅在服务已存在时执行；
#         首次部署（unit not-found）必须跳过而非失败；证书变更且服务已存在时仍 reload。
#   牙齿：去掉守卫后本测试变红；保留守卫变绿。
# 用法: tests/pki/test_t041_fresh_deploy_reload.sh
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2

pass_count=0
fail=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
check_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }

ROLE=roles/pki
TARGET="$ROLE/tasks/cluster_target.yml"

echo "== T041 pki cluster_target：首次部署服务不存在时跳过 reload =="

echo "-- A1 资产存在"
check "存在 $TARGET" test -f "$TARGET"

echo "-- A2 kube-apiserver reload 有“服务不存在则跳过”守卫"
# 探测任务：对 kube-apiserver 做存在性探测并 register
check "存在 kube-apiserver 服务存在性探测任务（systemctl show LoadState）" \
  bash -c "grep -q 'LoadState' '$TARGET' || grep -q 'list-unit-files' '$TARGET' || grep -q 'service_facts' '$TARGET'"
check "探测任务 register 了 kube-apiserver unit 变量" \
  grep -qE 'register:[[:space:]]*pki_apiserver_unit' "$TARGET"
check "探测任务限定 master + needs_sync + delegate_to target" \
  bash -c "awk '/探测 kube-apiserver 服务是否存在/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_target_scope == .master.' && awk '/探测 kube-apiserver 服务是否存在/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_target_needs_sync' && awk '/探测 kube-apiserver 服务是否存在/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'delegate_to:.*pki_target_host'"

# reload 任务仍保留原有条件
check "kube-apiserver reload 仍要求 pki_target_needs_sync" \
  bash -c "awk '/重载 kube-apiserver（master 证书已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_target_needs_sync'"
check "kube-apiserver reload 仍要求 pki_target_scope == master" \
  bash -c "awk '/重载 kube-apiserver（master 证书已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q \"pki_target_scope == 'master'\""

# 关键守卫：not-found 时跳过（服务不存在 => 不 restart）
check "kube-apiserver reload 在 unit not-found 时跳过（守卫接线 register 变量）" \
  bash -c "awk '/重载 kube-apiserver（master 证书已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_apiserver_unit' && awk '/重载 kube-apiserver（master 证书已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q \"not-found\""

# 守卫语义：仅当明确 not-found 才跳过（不存在/空stdout 不会误判为“存在而放行”的反向）；用 rc+stdout 精确匹配
check "kube-apiserver 守卫仅对 LoadState==not-found 精确跳过（rc==0 且 stdout trim）" \
  bash -c "awk '/重载 kube-apiserver（master 证书已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -qE 'pki_apiserver_unit.rc.*default' && awk '/重载 kube-apiserver（master 证书已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -qE \"stdout.*default.*trim|trim.*stdout\""

echo "-- A3 kubelet reload 有“服务不存在则跳过”守卫"
check "探测任务 register 了 kubelet unit 变量" \
  grep -qE 'register:[[:space:]]*pki_kubelet_unit' "$TARGET"
check "探测任务限定 node + needs_sync + delegate_to target" \
  bash -c "awk '/探测 kubelet 服务是否存在/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q \"pki_target_scope == 'node'\" && awk '/探测 kubelet 服务是否存在/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_target_needs_sync' && awk '/探测 kubelet 服务是否存在/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'delegate_to:.*pki_target_host'"

check "kubelet reload 仍要求 pki_target_needs_sync" \
  bash -c "awk '/重载 kubelet（node 凭据已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_target_needs_sync'"
check "kubelet reload 仍要求 pki_target_scope == node" \
  bash -c "awk '/重载 kubelet（node 凭据已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q \"pki_target_scope == 'node'\""
check "kubelet reload 在 unit not-found 时跳过（守卫接线 register 变量）" \
  bash -c "awk '/重载 kubelet（node 凭据已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_kubelet_unit' && awk '/重载 kubelet（node 凭据已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q \"not-found\""
check "kubelet 守卫仅对 LoadState==not-found 精确跳过（rc==0 且 stdout trim）" \
  bash -c "awk '/重载 kubelet（node 凭据已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -qE 'pki_kubelet_unit.rc.*default' && awk '/重载 kubelet（node 凭据已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -qE \"stdout.*default.*trim|trim.*stdout\""

echo "-- A4 不吞真实错误：探测失败不误判为 not-found（默认 rc=1 放行重启）"
check "apiserver 守卫默认 rc=1（探测异常时不当作 not-found）" \
  bash -c "awk '/重载 kube-apiserver（master 证书已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -qE \"default\(1\)\""
check "kubelet 守卫默认 rc=1（探测异常时不当作 not-found）" \
  bash -c "awk '/重载 kubelet（node 凭据已变）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -qE \"default\(1\)\""

echo "-- A5 探测为只读且 check_mode 安全"
check "apiserver 探测 changed_when: false" \
  bash -c "awk '/探测 kube-apiserver 服务是否存在/,/重载 kube-apiserver（master 证书已变）/{print}' '$TARGET' | grep -q 'changed_when: false'"
check "apiserver 探测 failed_when: false" \
  bash -c "awk '/探测 kube-apiserver 服务是否存在/,/重载 kube-apiserver（master 证书已变）/{print}' '$TARGET' | grep -q 'failed_when: false'"
check "apiserver 探测 check_mode: false（check 模式下也能判定）" \
  bash -c "awk '/探测 kube-apiserver 服务是否存在/,/重载 kube-apiserver（master 证书已变）/{print}' '$TARGET' | grep -q 'check_mode: false'"
check "kubelet 探测 changed_when/failed_when/check_mode 均安全" \
  bash -c "awk '/探测 kubelet 服务是否存在/,/重载 kubelet（node 凭据已变）/{print}' '$TARGET' | grep -q 'changed_when: false' && awk '/探测 kubelet 服务是否存在/,/重载 kubelet（node 凭据已变）/{print}' '$TARGET' | grep -q 'failed_when: false' && awk '/探测 kubelet 服务是否存在/,/重载 kubelet（node 凭据已变）/{print}' '$TARGET' | grep -q 'check_mode: false'"

echo ""
printf 'T041 结果: %d PASS, %d FAIL\n' "$pass_count" "$fail"
[[ "$fail" -eq 0 ]]
