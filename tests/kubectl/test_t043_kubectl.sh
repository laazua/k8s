#!/usr/bin/env bash
# =============================================================================
# T043 受管 kubectl 安装 + 路径统一
#   断言：kubectl role 存在（sha256+download+version断言+幂等）；control-plane/taints/node/cilium
#         统一使用受管路径变量；无裸 kubectl argv；干净 master 可由 role 安装。
#   牙齿：删 role/去变量/恢复裸 kubectl 会变红。
# 用法: tests/kubectl/test_t043_kubectl.sh
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2

pass_count=0
fail=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
check_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }

ROLE=roles/kubectl
CP=playbooks/control-plane.yml
TAINTS_PLAY=playbooks/taints.yml
NODE=playbooks/node.yml

echo "== T043 受管 kubectl 安装 + 路径统一 =="

echo "-- A1 kubectl role 资产存在"
check "存在 $ROLE/defaults/main.yml" test -f "$ROLE/defaults/main.yml"
check "存在 $ROLE/tasks/main.yml" test -f "$ROLE/tasks/main.yml"
check "存在 $ROLE/tasks/binary.yml" test -f "$ROLE/tasks/binary.yml"

echo "-- A2 defaults：版本/路径/sha256 可配置"
check "kubectl_version 默认跟随 k8s_version" \
  grep -qE 'kubectl_version:.*k8s_version' "$ROLE/defaults/main.yml"
check "kubectl_bin_dir 指向 k8s_bin_dir" \
  grep -qE 'kubectl_bin_dir:.*k8s_bin_dir' "$ROLE/defaults/main.yml"
check "kubectl_binary 指向 kubectl_bin_dir" \
  grep -qE 'kubectl_binary:.*kubectl_bin_dir' "$ROLE/defaults/main.yml"
check "kubectl_download_url 指向 dl.k8s.io" \
  grep -q 'dl.k8s.io' "$ROLE/defaults/main.yml"
check "kubectl_known_sha256 含 1.31.0" \
  grep -q '"1.31.0"' "$ROLE/defaults/main.yml"
check "kubectl_sha256 从 known_sha256 解析" \
  grep -qE 'kubectl_sha256:.*kubectl_known_sha256' "$ROLE/defaults/main.yml"

echo "-- A3 binary：download role + sha256 + 版本断言（幂等安装）"
check "binary 使用 download role" \
  grep -qE 'name:[[:space:]]*download|role:[[:space:]]*download' "$ROLE/tasks/binary.yml"
check "binary 校验 sha256 长度/格式" \
  grep -qE "is match\('\^\[0-9a-f\]\{64\}\$'\)|length == 64" "$ROLE/tasks/binary.yml"
check "binary 断言 kubectl version --client 与版本一致" \
  bash -c "grep -q 'version --client' '$ROLE/tasks/binary.yml' && grep -q 'kubectl_version' '$ROLE/tasks/binary.yml'"
check "binary 安装到 kubectl_binary" \
  grep -qE 'dest:.*kubectl_binary|path:.*kubectl_binary' "$ROLE/tasks/binary.yml"
check "binary 有 check_mode 安全/幂等控制" \
  grep -qE 'changed_when: false|creates:' "$ROLE/tasks/binary.yml"

echo "-- A4 canonical 变量"
check "group_vars/all 定义 k8s_kubectl_binary" \
  grep -q 'k8s_kubectl_binary' inventory/group_vars/all/main.yml
check "k8s_kubectl_binary 基于 k8s_bin_dir" \
  bash -c "grep 'k8s_kubectl_binary' inventory/group_vars/all/main.yml | grep -q 'k8s_bin_dir'"

echo "-- A5 control-plane.yml 接入 kubectl role + 无裸 kubectl"
check "control-plane.yml 包含 kubectl role" \
  grep -qE 'role:[[:space:]]*kubectl' "$CP"
check "control-plane.yml post_tasks 不再裸用 kubectl argv" \
  bash -c "! grep -qE '^[[:space:]]*- kubectl$' '$CP'"
check "control-plane.yml 使用 k8s_kubectl_binary 变量" \
  grep -q 'k8s_kubectl_binary' "$CP"

echo "-- A6 taints.yml 独立运行也安装 kubectl"
check "taints.yml 包含 kubectl role" \
  grep -qE 'role:[[:space:]]*kubectl' "$TAINTS_PLAY"

echo "-- A7 taints 默认路径统一"
check "taints defaults 不硬编码 /usr/local/bin/kubectl 字面量" \
  bash -c "! grep -qE '^taints_kubectl:[[:space:]]*/usr/local/bin/kubectl[[:space:]]*$' roles/taints/defaults/main.yml"
check "taints defaults 引用 k8s_kubectl_binary 或 k8s_bin_dir" \
  grep -qE 'k8s_kubectl_binary|k8s_bin_dir' roles/taints/defaults/main.yml

echo "-- A8 cilium/node 路径统一"
check "cilium_kubectl 默认不是裸 kubectl" \
  bash -c "! grep -qE '^cilium_kubectl:[[:space:]]*kubectl[[:space:]]*$' roles/cilium/defaults/main.yml"
check "cilium_kubectl 引用受管路径变量" \
  grep -qE 'k8s_kubectl_binary|k8s_bin_dir' roles/cilium/defaults/main.yml
check "node.yml kube-dns 查询不裸用 kubectl" \
  bash -c "! grep -qE 'cmd:.*\"kubectl ' '$NODE'"
check "node.yml 使用 k8s_kubectl_binary 变量" \
  grep -q 'k8s_kubectl_binary' "$NODE"

echo "-- A9 不改 VIP/端口口径"
check "control-plane.yml 仍引用 admin.conf" \
  grep -q 'admin.conf' "$CP"
check "control-plane.yml 无新增端口硬编码" \
  bash -c "! grep -qE '16443|:6443' '$CP'"

echo ""
printf 'T043 结果: %d PASS, %d FAIL\n' "$pass_count" "$fail"
[[ "$fail" -eq 0 ]]
