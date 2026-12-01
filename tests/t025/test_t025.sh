#!/usr/bin/env bash
# =============================================================================
#  T025 控制面移除 containerd（node-only 运行时收口）验收测试
#
#  TDD：先红后绿。修改 playbooks/control-plane.yml 前运行，A1/A2 必须 FAIL。
#
#  用法:
#    tests/t025/test_t025.sh              # 全量静态断言
#    tests/t025/test_t025.sh --static-only # 同上语义
#    tests/t025/test_t025.sh -h|--help     # 打印本头部
#
#  覆盖（契约 T025 A1–A6/A9/A10；v1.21 起按 k8s_topology 参数化）：
#    A1 hybrid（默认）control-plane 显式装配 containerd 且带 hybrid 门控；
#       control-plane-only 不含 containerd role（且两种模式仍含 kube-apiserver 防删空）
#    A2 master containerd stop/disable guard：service_facts + systemd(name=containerd,
#       state=stopped, enabled=false) + when(仅 control-plane-only 且 服务存在 且 主机不在 [k8s_node])
#    A3 node.yml roles 块仍含 containerd 且在 kubelet 之前
#    A4 未卸载二进制（无 containerd state=absent/删除命令）、SELinux/keepalived/kubelet 守卫保留
#    A5 T023/T024 测试不回退
#    A6 make lint / skeleton / full_flow --static-only / syntax / gen_vars_doc --check
#    A9 docs/usage.md 按拓扑说明 master 的运行时归属
#    A10 牙齿：删掉（hybrid）或加回（control-plane-only）containerd role / 删 guard 拓扑门控 → 判红
#
#  真机 A7/A8 由契约/handoff 留证（deploy 日志 + 服务读回），不在此静态脚本内。
#  输出协议：PASS/FAIL 逐条 + RESULT/PASS/FAIL/SKIP 汇总
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

for a in "$@"; do
  case "$a" in
    --static-only) ;;
    -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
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

# 提取 name 含 containerd 的 systemd guard 任务块
containerd_guard_block() {
  awk '
    /^[[:space:]]*-[[:space:]]*name:.*containerd/ { in_g=1 }
    in_g && /^[[:space:]]*-[[:space:]]*name:/ && $0 !~ /containerd/ { in_g=0 }
    in_g { print }
  ' "$1"
}

# A1 断言（参数化，供牙齿复用）
TOPO="$(sed -nE 's/^k8s_topology:[[:space:]]*"?([^"#]*)"?.*/\1/p' inventory/group_vars/all/main.yml 2>/dev/null | head -1)"
role_entry_block() {
  local f="$1" r="$2"
  awk -v want="$r" '
    $0 ~ "^[[:space:]]*-[[:space:]]*role:[[:space:]]*" want "([[:space:]]|$)" { in_r=1; print; next }
    in_r && /^[[:space:]]*-[[:space:]]*role:/ { in_r=0 }
    in_r && /^[^[:space:]#]/ { in_r=0 }
    in_r { print }
  ' "$f"
}
a1_ok() {
  local f="$1"
  [[ -f "$f" ]] || return 1
  roles_block "$f" | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*kube-apiserver([[:space:]]|$)' || return 1
  if [[ "$TOPO" == "hybrid" ]]; then
    roles_block "$f" | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*containerd([[:space:]]|$)' || return 1
    role_entry_block "$f" containerd | grep -qE 'k8s_hybrid_topology' || return 1
    return 0
  fi
  roles_block "$f" | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*containerd([[:space:]]|$)' && return 1
  return 0
}

# A2 断言（参数化，供牙齿复用）
has_containerd_guard() {
  local f="$1"
  local blk
  blk=$(containerd_guard_block "$f")
  [[ -n "$blk" ]] || return 1
  grep -qE 'name:[[:space:]]*containerd' <<<"$blk" || return 1
  grep -qE 'state:[[:space:]]*stopped' <<<"$blk" || return 1
  grep -qE 'enabled:[[:space:]]*false' <<<"$blk" || return 1
  grep -qF "'containerd.service' in ansible_facts.services" <<<"$blk" || return 1
  grep -qF "groups['k8s_node']" <<<"$blk" || return 1
  grep -qF 'inventory_hostname not in' <<<"$blk" || return 1
  grep -qE 'k8s_hybrid_topology' <<<"$blk" || return 1
  return 0
}
a2_ok() {
  local f="$1"
  grep -q 'ansible.builtin.service_facts' "$f" || return 1
  has_containerd_guard "$f" || return 1
  return 0
}

echo "== T025 控制面移除 containerd（node-only 运行时收口）=="

# ---------------------------------------------------------------------------
echo "-- A1 control-plane 的 containerd 归属（按 k8s_topology 参数化）"
# ---------------------------------------------------------------------------
check "A1 playbooks/control-plane.yml 存在" bash -c "[[ -f playbooks/control-plane.yml ]]"
if a1_ok playbooks/control-plane.yml; then
  if [[ "$TOPO" == "hybrid" ]]; then
    ok "A1(hybrid) roles 块含 '- role: containerd' 且带 hybrid 门控、仍含 kube-apiserver"
  else
    ok "A1(control-plane-only) roles 块无 '- role: containerd' 且仍含 kube-apiserver"
  fi
else
  if [[ "$TOPO" == "hybrid" ]]; then
    bad "A1(hybrid) roles 块含 '- role: containerd' 且带 hybrid 门控、仍含 kube-apiserver"
  else
    bad "A1(control-plane-only) roles 块无 '- role: containerd' 且仍含 kube-apiserver"
  fi
fi

# ---------------------------------------------------------------------------
echo "-- A2 master containerd stop/disable guard（仅 control-plane-only 生效）"
# ---------------------------------------------------------------------------
if a2_ok playbooks/control-plane.yml; then
  ok "A2 containerd guard：systemd stopped+disabled 且 when(非 hybrid & 服务存在 & 非 node)"
else
  bad "A2 containerd guard：systemd stopped+disabled 且 when(非 hybrid & 服务存在 & 非 node)"
fi

# ---------------------------------------------------------------------------
echo "-- A3 node play 仍含 containerd 且在 kubelet 之前"
# ---------------------------------------------------------------------------
check "A3 playbooks/node.yml 存在" bash -c "[[ -f playbooks/node.yml ]]"
node_roles=$(roles_block playbooks/node.yml)
if printf '%s\n' "$node_roles" | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*containerd([[:space:]]|$)'; then
  ok "A3 node.yml roles 块含 '- role: containerd'"
else
  bad "A3 node.yml roles 块含 '- role: containerd'"
fi
cd_ln=$(printf '%s\n' "$node_roles" | grep -nE 'role:[[:space:]]*containerd' | cut -d: -f1 | head -1)
kl_ln=$(printf '%s\n' "$node_roles" | grep -nE 'role:[[:space:]]*kubelet' | cut -d: -f1 | head -1)
if [[ -n "$cd_ln" && -n "$kl_ln" && "$cd_ln" -lt "$kl_ln" ]]; then
  ok "A3 containerd 在 kubelet 之前装配（运行时先就绪）"
else
  bad "A3 containerd 在 kubelet 之前装配（运行时先就绪）"
fi

# ---------------------------------------------------------------------------
echo "-- A4 未卸载二进制 / 守卫保留"
# ---------------------------------------------------------------------------
if grep -qE 'containerd.*state:[[:space:]]*absent|state:[[:space:]]*absent.*containerd|remove.*containerd|uninstall.*containerd' playbooks/control-plane.yml; then
  bad "A4 control-plane 无 containerd 卸载（不删二进制）"
else
  ok "A4 control-plane 无 containerd 卸载（不删二进制）"
fi
check "A4 SELinux/keepalived 守卫保留（ha-selinux tag）" \
  bash -c "grep -q 'control-plane:ha-selinux' playbooks/control-plane.yml"
check "A4 keepalived/haproxy role 保留" \
  bash -c "grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*keepalived' playbooks/control-plane.yml && grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*haproxy' playbooks/control-plane.yml"
check "A4 T023 kubelet 守卫保留" \
  bash -c "grep -qF \"'kubelet.service' in ansible_facts.services\" playbooks/control-plane.yml"

# ---------------------------------------------------------------------------
echo "-- A5 T023/T024 不回退"
# ---------------------------------------------------------------------------
check "A5 bash tests/t023/test_t023.sh rc=0" bash -c "bash tests/t023/test_t023.sh >/dev/null 2>&1"
check "A5 bash tests/t024/test_t024.sh rc=0" bash -c "bash tests/t024/test_t024.sh >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A6 静态门禁全绿"
# ---------------------------------------------------------------------------
check "A6 make lint rc=0" bash -c "make lint >/dev/null 2>&1"
check "A6 tests/skeleton/test_skeleton.sh rc=0" bash -c "tests/skeleton/test_skeleton.sh >/dev/null 2>&1"
check "A6 tests/e2e/full_flow.sh --static-only rc=0" bash -c "bash tests/e2e/full_flow.sh --static-only >/dev/null 2>&1"
check "A6 make syntax INVENTORY=inventory/hosts.ini rc=0" bash -c "make syntax INVENTORY=inventory/hosts.ini >/dev/null 2>&1"
check "A6 python3 scripts/gen_vars_doc.py --check rc=0" bash -c "python3 scripts/gen_vars_doc.py --check >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A9 文档按拓扑说明运行时归属"
# ---------------------------------------------------------------------------
if [[ "$TOPO" == "hybrid" ]]; then
  check "A9(hybrid) docs/usage.md 说明 master 显式装配 containerd/kubelet/kube-proxy" \
    bash -c "grep -qF 'k8s_topology' docs/usage.md && grep -q 'hybrid' docs/usage.md && grep -qE 'containerd.*kubelet.*kube-proxy|kube-proxy.*kubelet.*containerd' docs/usage.md"
else
  check "A9(control-plane-only) docs/usage.md 明确 master 不装/不运行 containerd" \
    bash -c "grep -qF 'master 不装、不运行 containerd' docs/usage.md"
  check "A9(control-plane-only) docs/usage.md 明确运行时只属 node" \
    bash -c "grep -qF 'containerd 运行时只属' docs/usage.md && grep -q 'node.yml' docs/usage.md"
fi
# matrix: hybrid 行必须声明 master 也是 Node
check "A9 docs/usage.md 覆盖两种拓扑取值" \
  bash -c "grep -q 'hybrid' docs/usage.md && grep -q 'control-plane-only' docs/usage.md"

# ---------------------------------------------------------------------------
echo "-- A10 牙齿：回滚实现必判红"
# ---------------------------------------------------------------------------
teeth_dir="$(mktemp -d /tmp/opencode/t025_teeth.XXXXXX)"
trap 'rm -rf "$teeth_dir"' EXIT
if [[ "$TOPO" == "hybrid" ]]; then
  # ① hybrid：删掉 containerd role → A1 必判红
  awk '/^[[:space:]]*-[[:space:]]*role:[[:space:]]*containerd/ {skip=1; next} skip && /^[^[:space:]#]/ {skip=0} !skip' \
    playbooks/control-plane.yml >"$teeth_dir/without_role.yml"
  if a1_ok "$teeth_dir/without_role.yml"; then
    bad "A10 牙齿：删掉 containerd role 时 A1 判红"
  else
    ok "A10 牙齿：删掉 containerd role 时 A1 判红"
  fi
else
  # ① control-plane-only：把 containerd role 加回 → A1 必判红
  awk '{print; if ($0 ~ /-[[:space:]]*role:[[:space:]]*kube-apiserver/) print "    - role: containerd"}' \
    playbooks/control-plane.yml >"$teeth_dir/with_role.yml"
  if a1_ok "$teeth_dir/with_role.yml"; then
    bad "A10 牙齿：把 containerd role 加回时 A1 判红"
  else
    ok "A10 牙齿：把 containerd role 加回时 A1 判红"
  fi
fi
# ② 完整 guard  synth 判绿、删 when 条件后判红（同一断言逻辑）
cat >"$teeth_dir/guard_ok.yml" <<'YAML'
    - name: "control-plane | 停止并禁用残留 containerd"
      ansible.builtin.systemd:
        name: containerd
        state: stopped
        enabled: false
      when:
        - not (k8s_hybrid_topology | default(false) | bool)
        - "'containerd.service' in ansible_facts.services"
        - "inventory_hostname not in (groups['k8s_node'] | default([]))"
      tags: [control-plane, "control-plane:containerd-guard"]
YAML
check "A10 牙齿：完整 guard 被同一逻辑判绿" has_containerd_guard "$teeth_dir/guard_ok.yml"
grep -v 'containerd.service' "$teeth_dir/guard_ok.yml" >"$teeth_dir/guard_bad.yml"
if has_containerd_guard "$teeth_dir/guard_bad.yml"; then
  bad "A10 牙齿：删掉 when(服务存在) 条件后 guard 判红"
else
  ok "A10 牙齿：删掉 when(服务存在) 条件后 guard 判红"
fi
grep -v 'k8s_hybrid_topology' "$teeth_dir/guard_ok.yml" >"$teeth_dir/guard_no_topo.yml"
if has_containerd_guard "$teeth_dir/guard_no_topo.yml"; then
  bad "A10 牙齿：删掉拓扑门控后 guard 判红"
else
  ok "A10 牙齿：删掉拓扑门控后 guard 判红"
fi

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
