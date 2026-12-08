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

echo "-- A1b control-plane（hybrid master）不再写 bridge CNI"
check_not "control-plane.yml 不再 copy 10-bridge.conflist（master 也不写 bridge）" \
  bash -c "grep -q 'dest:.*10-bridge.conflist' playbooks/control-plane.yml"
check "control-plane.yml 清理 10-bridge.conflist（state: absent）" \
  bash -c "grep -q '10-bridge.conflist' playbooks/control-plane.yml && grep -B3 -A10 '10-bridge.conflist' playbooks/control-plane.yml | grep -q 'state: absent'"

echo "-- A2 cilium apply 可在 deploy 中生效"
check "cilium_apply 默认 true（或显式启用）" \
  bash -c "grep -qE '^cilium_apply:[[:space:]]*true' '$CDEF' || grep -qE '^cilium_apply:[[:space:]]*true' inventory/group_vars/all/main.yml"

echo "-- A3 Cilium CNI 配置管理启用"
check "cilium config 含 cni-exclusive true" \
  grep -q 'cni-exclusive' "$CTMPL"
check "cilium config 含 write-cni-conf-when-ready" \
  grep -q 'write-cni-conf-when-ready' "$CTMPL"
# 回归牙齿（T046 r2）：ConfigMap 键名必须是 agent flag（连字符），
# Helm 值名（点号 cni.install/cni.bin-path…）会被 agent 当未知 flag 静默忽略，
# 导致 install-cni 不生效、宿主 /opt/cni/bin 无 cilium-cni、Pod 无法建沙箱。
check "cilium config 含 install-cni: true（agent flag）" \
  bash -c "grep -qE '^  install-cni:[[:space:]]*\"?true' '$CTMPL'"
check "cilium config 含 cni-bin-path" \
  bash -c "grep -qE '^  cni-bin-path:' '$CTMPL'"
check "cilium config 含 cni-conf-path" \
  bash -c "grep -qE '^  cni-conf-path:' '$CTMPL'"
check_not "cilium config 不含点号 Helm 值名（cni.install/cni.bin-path/cni.conf-path/cni.chaining-mode/cni.exclusive）" \
  bash -c "grep -qE '^  cni\.(install|bin-path|conf-path|chaining-mode|exclusive):' '$CTMPL'"

echo "-- A3b apply 后让 ConfigMap 新 flag 真正生效（agent 不热加载）"
check "apply.yml 在 apply 后 rollout restart ds/cilium" \
  bash -c "grep -q 'rollout' roles/cilium/tasks/apply.yml && grep -q 'restart' roles/cilium/tasks/apply.yml && grep -q 'ds/cilium' roles/cilium/tasks/apply.yml"
check "apply.yml 等 cilium rollout status（Ready 后才算完成）" \
  bash -c "grep -q 'rollout' roles/cilium/tasks/apply.yml && grep -q 'status' roles/cilium/tasks/apply.yml"

echo "-- A3c DS 用 initContainer 安装 cilium-cni 二进制（agent install-cni 只写配置）"
check "DaemonSet 含 initContainers 安装 cilium-cni 二进制" \
  bash -c "grep -q 'initContainers:' '$CTMPL' && grep -q 'install-cni-binaries' '$CTMPL'"
check "initContainer 将 cilium-cni 拷入 /host/opt/cni/bin" \
  bash -c "grep -q 'install-cni-binaries' '$CTMPL' && grep -q '/opt/cni/bin/cilium-cni' '$CTMPL' && grep -q '/host/opt/cni/bin/cilium-cni' '$CTMPL'"

echo "-- A4 不改端口/URL 口径"
check_not "node.yml 未引入 16443/6443 硬编码变更" \
  bash -c "grep -qE 'haproxy_port:[[:space:]]*6443|k8s_apiserver_port:[[:space:]]*16443' '$NODE'"

echo "-- A5 cilium role 保留 kubectl 受管路径"
check "cilium defaults 使用 k8s_kubectl_binary" \
  grep -q 'k8s_kubectl_binary' "$CDEF"

echo ""
printf 'T046 结果: %d PASS, %d FAIL\n' "$pass_count" "$fail"
[[ "$fail" -eq 0 ]]
