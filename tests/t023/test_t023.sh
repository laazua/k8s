#!/usr/bin/env bash
# =============================================================================
#  T023 控制面组件归属收口（master 不装 kubelet）验收测试
#
#   TDD：先红后绿。修改 playbooks/control-plane.yml 前运行，A1 必须 FAIL。
#
#  用法:
#    tests/t023/test_t023.sh              # 全量静态断言
#    tests/t023/test_t023.sh --static-only # 同上语义
#    tests/t023/test_t023.sh -h|--help     # 打印本头部
#
#  覆盖（契约 T023 A1–A14；v1.21 起按 k8s_topology 参数化）：
#    A1 control-plane.yml 的 roles 块：control-plane-only 不含 kubelet/kube-proxy/containerd；
#       hybrid（默认）显式含三者且带 hybrid 门控（T027 让 T023 语义随拓扑切换）
#       （用 awk 限定 roles: 到下一个顶层键，避免头部注释中的 kubelet 字样误判）
#    A2 node.yml 的 roles 块含 kubelet 与 kube-proxy
#    A3 本脚本存在且 bash -n 通过；pki 按 pki_kubelet_hosts 签发（hybrid 并入 master）
#    A4 make lint / tests/skeleton / full_flow --static-only 均 rc=0
#    A5-A10（r2/D1 残留收口）cluster-addons 的 kubelet 凭据处理由拓扑开关决定：
#       defaults 声明开关、control-plane 绑定 k8s_topology、validate/facts/kubeconfigs/verify 按开关条件化
#    A11（r3）control-plane.yml 的 roles 块不含 taints（污点属 T028）
#    A12（r3）control-plane play 无「等待控制面 Node」任务；taints.yml 保留为显式混合拓扑入口
#    A13（r3）control-plane-only 时 master 不跑 kubelet：仅当 kubelet.service 存在且主机不在
#       [k8s_node] 时幂等 stopped + enabled: false（hybrid 下该 guard 被拓扑门控关闭）
#    A14（r3）牙齿：合成 roles/任务名喂给同一断言逻辑时必须判红
#
#  输出协议：PASS/FAIL 逐条 + RESULT/PASS/FAIL/SKIP 汇总
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

for a in "$@"; do
  case "$a" in
    --static-only) ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "未知参数: $a" >&2; exit 2 ;;
  esac
done

pass_count=0
fail=0
skip_count=0
ok()   { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi
}

# 截取 play 的 roles: 块（从 roles: 下一行到下一个顶层键或文件末）
roles_block() {
  awk '
    /^[[:space:]]*roles:[[:space:]]*$/ { in_roles=1; next }
    in_roles && /^[^[:space:]#]/ { in_roles=0 }
    in_roles { print }
  ' "$1"
}

# 拓扑默认值（v1.21：hybrid 默认；control-plane-only 为可选模式）
topology_default() {
  sed -nE 's/^k8s_topology:[[:space:]]*"?([^"#]*)"?.*/\1/p' inventory/group_vars/all/main.yml 2>/dev/null | head -1
}
TOPO="$(topology_default)"

# 截取单个 role 条目块
role_entry_block() {
  local f="$1" r="$2"
  awk -v want="$r" '
    $0 ~ "^[[:space:]]*-[[:space:]]*role:[[:space:]]*" want "([[:space:]]|$)" { in_r=1; print; next }
    in_r && /^[[:space:]]*-[[:space:]]*role:/ { in_r=0 }
    in_r && /^[^[:space:]#]/ { in_r=0 }
    in_r { print }
  ' "$f"
}

echo "== T023 控制面组件归属收口（master 不装 kubelet）=="

# ---------------------------------------------------------------------------
echo "-- A1 control-plane play 的运行时角色归属（按 k8s_topology 参数化）"
# ---------------------------------------------------------------------------
check "A1 playbooks/control-plane.yml 存在" bash -c "[[ -f playbooks/control-plane.yml ]]"
if [[ "$TOPO" == "hybrid" ]]; then
  for r in containerd kubelet kube-proxy; do
    if roles_block playbooks/control-plane.yml | grep -qE "^[[:space:]]*-[[:space:]]*role:[[:space:]]*$r([[:space:]]|\$)"; then
      ok "A1(hybrid) control-plane.yml roles 块含 '- role: $r'"
    else
      bad "A1(hybrid) control-plane.yml roles 块含 '- role: $r'"
    fi
    if role_entry_block playbooks/control-plane.yml "$r" | grep -qE 'k8s_hybrid_topology'; then
      ok "A1(hybrid) role:$r 带 hybrid 拓扑门控"
    else
      bad "A1(hybrid) role:$r 带 hybrid 拓扑门控"
    fi
  done
else
  for r in containerd kubelet kube-proxy; do
    if roles_block playbooks/control-plane.yml | grep -qE "^[[:space:]]*-[[:space:]]*role:[[:space:]]*$r([[:space:]]|\$)"; then
      bad "A1(control-plane-only) control-plane.yml roles 块内无 '- role: $r'"
    else
      ok "A1(control-plane-only) control-plane.yml roles 块内无 '- role: $r'"
    fi
  done
fi
if [[ -n "$(roles_block playbooks/control-plane.yml)" ]] \
   && roles_block playbooks/control-plane.yml | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*kube-apiserver([[:space:]]|$)'; then
  ok "A1 control-plane.yml roles 块非空且仍含 kube-apiserver（防删空投机）"
else
  bad "A1 control-plane.yml roles 块非空且仍含 kube-apiserver（防删空投机）"
fi

# ---------------------------------------------------------------------------
echo "-- A2 node play 含 kubelet 与 kube-proxy role"
# ---------------------------------------------------------------------------
check "A2 playbooks/node.yml 存在" bash -c "[[ -f playbooks/node.yml ]]"
if roles_block playbooks/node.yml | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*kubelet([[:space:]]|$)'; then
  ok "A2 node.yml roles 块含 '- role: kubelet'"
else
  bad "A2 node.yml roles 块含 '- role: kubelet'"
fi
if roles_block playbooks/node.yml | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*kube-proxy([[:space:]]|$)'; then
  ok "A2 node.yml roles 块含 '- role: kube-proxy'"
else
  bad "A2 node.yml roles 块含 '- role: kube-proxy'"
fi

# ---------------------------------------------------------------------------
echo "-- A3 测试脚本自身 + pki 按 pki_kubelet_hosts 签发（hybrid 并入 master）"
# ---------------------------------------------------------------------------
check "A3 tests/t023/test_t023.sh bash -n rc=0" bash -c "bash -n tests/t023/test_t023.sh"
check "A3(附带) pki facts 的 kubelet 证书清单 loop pki_kubelet_hosts" \
  bash -c "grep -q 'loop: \"{{ pki_kubelet_hosts }}\"' roles/pki/tasks/facts.yml"
check "A3(附带) pki_kubelet_hosts 由 k8s_hybrid_topology 决定是否并入 k8s_master" \
  bash -c "grep -qE '^pki_kubelet_hosts:' roles/pki/defaults/main.yml && grep -qF 'groups[pki_master_group]' roles/pki/defaults/main.yml && grep -qF 'k8s_hybrid_topology' roles/pki/defaults/main.yml"
if [[ "$TOPO" == "hybrid" ]]; then
  check "A3(hybrid) 默认拓扑下 kubelet 证书范围含 [k8s_master]" \
    bash -c "grep -A4 '^pki_kubelet_hosts:' roles/pki/defaults/main.yml | grep -qF 'groups[pki_master_group]'"
else
  check "A3(control-plane-only) kubelet 证书范围由 hybrid 开关关闭 master" \
    bash -c "grep -A4 '^pki_kubelet_hosts:' roles/pki/defaults/main.yml | grep -qF 'else []'"
fi

# ---------------------------------------------------------------------------
echo "-- A4 交付门禁不回退"
# ---------------------------------------------------------------------------
check "A4 make lint rc=0" bash -c "make lint >/dev/null 2>&1"
check "A4 tests/skeleton/test_skeleton.sh rc=0" \
  bash -c "tests/skeleton/test_skeleton.sh >/dev/null 2>&1"
check "A4 tests/e2e/full_flow.sh --static-only rc=0" \
  bash -c "tests/e2e/full_flow.sh --static-only >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A5-A10 cluster-addons 不再有 master kubelet 证书依赖（r2 / D1 残留收口）"
# ---------------------------------------------------------------------------
# 截取 cluster-addons role 块（从 '- role: cluster-addons' 到下一个 role 或顶层键）
addons_role_block() {
  awk '
    /^[[:space:]]*-[[:space:]]*role:[[:space:]]*cluster-addons([[:space:]]|$)/ { in_r=1; next }
    in_r && /^[[:space:]]*-[[:space:]]*role:/ { in_r=0 }
    in_r && /^[^[:space:]#]/ { in_r=0 }
    in_r { print }
  ' "$1"
}

check "A5 defaults 声明 cluster_addons_kubelet_enabled 开关" \
  bash -c "grep -qE '^cluster_addons_kubelet_enabled:' roles/cluster-addons/defaults/main.yml"
if addons_role_block playbooks/control-plane.yml | grep -qE 'cluster_addons_kubelet_enabled:[[:space:]]*.*k8s_(hybrid_)?topology'; then
  ok "A6 control-plane 的 cluster-addons kubelet 凭据开关绑定 k8s_topology"
else
  bad "A6 control-plane 的 cluster-addons kubelet 凭据开关绑定 k8s_topology"
fi
check "A7 cluster-addons validate 的 leaf 校验改为条件化清单（不再无条件含 kubelet leaf）" \
  bash -c "grep -q 'loop: \"{{ cluster_addons_leaf_items }}\"' roles/cluster-addons/tasks/validate.yml"
check "A8 cluster-addons facts 的 kubelet leaf slurp 按开关条件化" \
  bash -c "grep -q 'when: cluster_addons_kubelet_enabled' roles/cluster-addons/tasks/facts.yml"
check "A9 cluster-addons 渲染 kubelet.conf 按开关条件化" \
  bash -c "grep -q 'when: cluster_addons_kubelet_enabled' roles/cluster-addons/tasks/kubeconfigs.yml"
check "A10 cluster-addons verify 的 kubeconfig 自检改为条件化清单" \
  bash -c "grep -q 'loop: \"{{ cluster_addons_kubeconfig_items }}\"' roles/cluster-addons/tasks/verify.yml"

# ---------------------------------------------------------------------------
echo "-- A11-A12 control-plane 不等待/不写 master Node；taints 仅混合拓扑入口"
# ---------------------------------------------------------------------------
if roles_block playbooks/control-plane.yml | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*taints([[:space:]]|$)'; then
  bad "A11 control-plane.yml roles 块不含 '- role: taints'"
else
  ok "A11 control-plane.yml roles 块不含 '- role: taints'"
fi
if grep -qF '等待控制面 Node' playbooks/control-plane.yml; then
  bad "A12 control-plane play 无「等待控制面 Node」任务"
else
  ok "A12 control-plane play 无「等待控制面 Node」任务"
fi
check "A12 playbooks/taints.yml 仍编排 taints role（混合拓扑入口）" \
  bash -c "grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*taints([[:space:]]|$)' playbooks/taints.yml"
check "A12 taints.yml 目标仍为 k8s_master（显式混合拓扑入口）" \
  bash -c "grep -q 'hosts: k8s_master' playbooks/taints.yml"

# ---------------------------------------------------------------------------
echo "-- A13 master kubelet guard 只在 control-plane-only 生效"
# ---------------------------------------------------------------------------
check "A13 control-plane 采集 systemd 服务清单以识别残留 kubelet" \
  bash -c "grep -q 'ansible.builtin.service_facts' playbooks/control-plane.yml"
if grep -qE 'state:[[:space:]]*stopped' playbooks/control-plane.yml \
   && grep -qE 'enabled:[[:space:]]*false' playbooks/control-plane.yml; then
  ok "A13 control-plane 对 kubelet 执行 stopped + enabled: false"
else
  bad "A13 control-plane 对 kubelet 执行 stopped + enabled: false"
fi
check "A13 仅当 kubelet.service 存在时处理（服务不存在则跳过）" \
  bash -c "grep -qF \"'kubelet.service' in ansible_facts.services\" playbooks/control-plane.yml"
check "A13 混合拓扑（主机同时在 [k8s_node]）不误停 kubelet" \
  bash -c "grep -qF \"groups['k8s_node']\" playbooks/control-plane.yml"
kubelet_guard=$(awk '/^[[:space:]]*-[[:space:]]*name:.*残留 kubelet/ {g=1} g && /^[[:space:]]*-[[:space:]]*name:/ && $0 !~ /残留 kubelet/ {g=0} g' playbooks/control-plane.yml)
if grep -qE 'k8s_hybrid_topology' <<<"$kubelet_guard"; then
  ok "A13 kubelet guard 被拓扑门控（hybrid 下不停 master kubelet）"
else
  bad "A13 kubelet guard 被拓扑门控（hybrid 下不停 master kubelet）"
fi

# ---------------------------------------------------------------------------
echo "-- A14 牙齿：合成输入喂给同一断言逻辑时必须判红"
# ---------------------------------------------------------------------------
teeth_dir="$(mktemp -d /tmp/opencode/t023_teeth.XXXXXX)"
trap 'rm -rf "$teeth_dir"' EXIT
cat >"$teeth_dir/control-plane.yml" <<'YAML'
- name: synthetic
  roles:
    - role: kube-apiserver
    - role: taints
  post_tasks: []
YAML
if roles_block "$teeth_dir/control-plane.yml" | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*taints([[:space:]]|$)'; then
  ok "A14 牙齿：roles 块含 taints 时 A11 断言会红"
else
  bad "A14 牙齿：roles 块含 taints 时 A11 断言会红"
fi
printf '%s\n' '- name: "taints:nodes | 等待控制面 Node 对象出现"' >"$teeth_dir/wait.yml"
if grep -qF '等待控制面 Node' "$teeth_dir/wait.yml"; then
  ok "A14 牙齿：出现「等待控制面 Node」任务时 A12 断言会红"
else
  bad "A14 牙齿：出现「等待控制面 Node」任务时 A12 断言会红"
fi

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
