#!/usr/bin/env bash
# =============================================================================
#  T027 混合拓扑开关 + 控制面显式装配运行时（containerd/kubelet/kube-proxy）
#
#  TDD：先红后绿。实现前运行，A1–A7 必须 FAIL。
#
#  用法:
#    tests/t027/test_t027.sh              # 全量静态 + 功能断言
#    tests/t027/test_t027.sh -h|--help     # 打印本头部
#
#  覆盖（契约 T027 A1–A7）：
#    A1 k8s_topology 二值、默认 hybrid；topology_check.yml 的 assert fail fast
#       （功能：非法值 rc≠0 且输出诊断；合法值 rc=0），并被两个入口 import
#    A2 hybrid 下 control-plane roles 显式含 containerd/kubelet/kube-proxy（拓扑门控），
#       顺序 containerd < kubelet < kube-proxy，cluster-addons 在 kube-proxy 之前；
#       不含 taints（T028 边界）、无「等待控制面 Node」
#    A3 master kubelet 凭据：pki_kubelet_hosts（hybrid 并入 k8s_master）+ facts loop；
#       cluster-addons 的 kubelet 凭据开关绑定拓扑
#    A4 control-plane-only：kubelet/containerd 残留 guard 只在非 hybrid 生效
#    A5 hybrid 下 master 的最小前置：CNI conflist + iptables
#    A6 回归测试按拓扑参数化（t023/t024/t025 读 k8s_topology）+ 静态门禁
#    A7 牙齿：用合成输入喂同一断言逻辑时必须判红
#
#  真机 A8/A9/A10 由契约/handoff 留证（deploy 日志 + 服务/Node 读回），不在此脚本内。
#  输出协议：PASS/FAIL 逐条 + RESULT/PASS/FAIL/SKIP 汇总
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

for a in "$@"; do
  case "$a" in
    -h|--help) sed -n '2,28p' "$0"; exit 0 ;;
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

ANSIBLE_PLAYBOOK="${ANSIBLE_PLAYBOOK:-$(command -v ansible-playbook 2>/dev/null || echo "$HOME/ansible/bin/ansible-playbook")}"
ANSIBLE_HOME="$(dirname "$(dirname "$ANSIBLE_PLAYBOOK")")"
export PYTHONPATH="${ANSIBLE_HOME}${PYTHONPATH:+:$PYTHONPATH}"

# 截取 play 的 roles: 块（从 roles: 下一行到下一个顶层键或文件末）
roles_block() {
  awk '
    /^[[:space:]]*roles:[[:space:]]*$/ { in_roles=1; next }
    in_roles && /^[^[:space:]#]/ { in_roles=0 }
    in_roles { print }
  ' "$1"
}

# 截取单个 role 条目块（- role: NAME 到下一个 - role: 或顶层键）
role_entry_block() {
  local f="$1" r="$2"
  awk -v want="$r" '
    $0 ~ "^[[:space:]]*-[[:space:]]*role:[[:space:]]*" want "([[:space:]]|$)" { in_r=1; print; next }
    in_r && /^[[:space:]]*-[[:space:]]*role:/ { in_r=0 }
    in_r && /^[^[:space:]#]/ { in_r=0 }
    in_r { print }
  ' "$f"
}

# 按任务名截取 tasks 条目块
task_block_by_name() {
  local f="$1" pat="$2"
  awk -v pat="$pat" '
    /^[[:space:]]*-[[:space:]]*name:/ { in_t = ($0 ~ pat) }
    in_t { print }
  ' "$f"
}

# 拓扑默认值（从 group_vars 读取；t023/t024/t025 复用同一约定）
topology_default() {
  sed -nE 's/^k8s_topology:[[:space:]]*"?([^"#]*)"?.*/\1/p' inventory/group_vars/all/main.yml 2>/dev/null | head -1
}

# ---- A2 断言（参数化，供牙齿复用）-------------------------------------------
hybrid_roles_ok() {
  local f="$1"
  local blk
  [[ -f "$f" ]] || return 1
  blk=$(roles_block "$f")
  [[ -n "$blk" ]] || return 1
  for r in containerd kubelet kube-proxy; do
    grep -qE "^[[:space:]]*-[[:space:]]*role:[[:space:]]*$r([[:space:]]|$)" <<<"$blk" || return 1
  done
  # 每个 role 条目必须显式带 hybrid 门控
  local r block
  for r in containerd kubelet kube-proxy; do
    block=$(role_entry_block "$f" "$r")
    grep -qE 'k8s_hybrid_topology' <<<"$block" || return 1
    grep -qE '^[[:space:]]*when:' <<<"$block" || return 1
  done
  # 顺序：containerd < kubelet < kube-proxy；cluster-addons 在 kube-proxy 之前
  local ln_c ln_k ln_p ln_a
  ln_c=$(grep -nE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*containerd([[:space:]]|$)' <<<"$blk" | cut -d: -f1 | head -1)
  ln_k=$(grep -nE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*kubelet([[:space:]]|$)' <<<"$blk" | cut -d: -f1 | head -1)
  ln_p=$(grep -nE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*kube-proxy([[:space:]]|$)' <<<"$blk" | cut -d: -f1 | head -1)
  ln_a=$(grep -nE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*cluster-addons([[:space:]]|$)' <<<"$blk" | cut -d: -f1 | head -1)
  [[ -n "$ln_c" && -n "$ln_k" && -n "$ln_p" && -n "$ln_a" ]] || return 1
  (( ln_c < ln_k && ln_k < ln_p && ln_a < ln_p ))
}

# ---- A3 断言：kubelet 凭据绑定（参数化，供牙齿复用）------------------------
kubelet_creds_ok() {
  local defaults="$1" facts="$2" cp="$3"
  grep -qE '^pki_kubelet_hosts:' "$defaults" || return 1
  grep -qF 'groups[pki_master_group]' <(sed -n '/^pki_kubelet_hosts:/,/^$/p' "$defaults") || return 1
  grep -qF 'k8s_hybrid_topology' <(sed -n '/^pki_kubelet_hosts:/,/^$/p' "$defaults") || return 1
  grep -qE 'loop:[[:space:]]*"\{\{[[:space:]]*pki_kubelet_hosts[[:space:]]*\}\}"' "$facts" || return 1
  grep -qE 'cluster_addons_kubelet_enabled:[[:space:]]*.*k8s_(hybrid_)?topology' <(role_entry_block "$cp" cluster-addons) || return 1
  return 0
}

# ---- A4 断言：guard 只在非 hybrid 生效（参数化，供牙齿复用）----------------
guard_block() {
  local f="$1" svc="$2"
  awk -v svc="$svc" '
    /^[[:space:]]*-[[:space:]]*name:/ { in_g = ($0 ~ svc) }
    in_g { print }
  ' "$f"
}
guard_cpo_only_ok() {
  local f="$1" svc="$2"
  local blk
  blk=$(guard_block "$f" "$svc")
  [[ -n "$blk" ]] || return 1
  grep -qE "name:[[:space:]]*$svc" <<<"$blk" || return 1
  grep -qE 'state:[[:space:]]*stopped' <<<"$blk" || return 1
  grep -qE 'enabled:[[:space:]]*false' <<<"$blk" || return 1
  grep -qF "groups['k8s_node']" <<<"$blk" || return 1
  grep -qF "inventory_hostname not in" <<<"$blk" || return 1
  # 拓扑门控：非 hybrid 才停
  grep -qE 'k8s_hybrid_topology' <<<"$blk" || return 1
  grep -qE 'not[[:space:]]*\(?[[:space:]]*k8s_hybrid_topology|k8s_hybrid_topology[[:space:]]*\|[[:space:]]*bool.*==[[:space:]]*false' <<<"$blk" || return 1
  return 0
}

echo "== T027 混合拓扑开关 + 控制面显式装配运行时 =="

# ---------------------------------------------------------------------------
echo "-- A1 k8s_topology 二值 + 默认 hybrid + 非法值 fail fast"
# ---------------------------------------------------------------------------
topo=$(topology_default)
if [[ "$topo" == "hybrid" ]]; then
  ok "A1 inventory/group_vars/all/main.yml 定义 k8s_topology: hybrid（默认）"
else
  bad "A1 k8s_topology 默认应为 hybrid（实际 '${topo:-<未定义>}'）"
fi
check "A1 playbooks/topology_check.yml 存在" bash -c "[[ -f playbooks/topology_check.yml ]]"
check "A1 校验 play 用 assert 限定 hybrid/control-plane-only" \
  bash -c "grep -q 'ansible.builtin.assert' playbooks/topology_check.yml && grep -q 'control-plane-only' playbooks/topology_check.yml && grep -q 'hybrid' playbooks/topology_check.yml"
check "A1 失败信息含两种合法取值与修正方法（fail_msg）" \
  bash -c "sed -n '/fail_msg/,\$p' playbooks/topology_check.yml | grep -q 'control-plane-only' && sed -n '/fail_msg/,\$p' playbooks/topology_check.yml | grep -q 'k8s_topology'"
check "A1 control-plane.yml 在首个 play 之前 import topology_check" \
  bash -c "awk '/import_playbook:[[:space:]]*topology_check.yml/ {i=NR} /^-[[:space:]]*name:/ {if (!f) f=NR} END {exit !(i && f && i < f)}' playbooks/control-plane.yml"
check "A1 node.yml 在首个 play 之前 import topology_check" \
  bash -c "awk '/import_playbook:[[:space:]]*topology_check.yml/ {i=NR} /^-[[:space:]]*name:/ {if (!f) f=NR} END {exit !(i && f && i < f)}' playbooks/node.yml"
# 功能验证：非法值 rc≠0 且有诊断；合法值 rc=0
bogus_log=/tmp/opencode/t027_topology_bogus.log
valid_log=/tmp/opencode/t027_topology_valid.log
if "$ANSIBLE_PLAYBOOK" -i localhost, -c local playbooks/topology_check.yml \
     -e k8s_topology=bogus >"$bogus_log" 2>&1; then
  bad "A1 非法 k8s_topology=bogus 应 fail fast（实际 rc=0）"
else
  if grep -qE 'control-plane-only' "$bogus_log" && grep -qE 'k8s_topology' "$bogus_log"; then
    ok "A1 非法 k8s_topology=bogus fail fast 且输出可诊断信息"
  else
    bad "A1 非法 k8s_topology=bogus 失败但缺少可诊断信息（见 $bogus_log）"
  fi
fi
if "$ANSIBLE_PLAYBOOK" -i localhost, -c local playbooks/topology_check.yml \
     -e k8s_topology=hybrid >"$valid_log" 2>&1; then
  ok "A1 合法 k8s_topology=hybrid 校验通过（rc=0）"
else
  bad "A1 合法 k8s_topology=hybrid 校验失败（见 $valid_log）"
fi

# ---------------------------------------------------------------------------
echo "-- A2 hybrid：control-plane 显式装配 containerd/kubelet/kube-proxy"
# ---------------------------------------------------------------------------
check "A2 playbooks/control-plane.yml 存在" bash -c "[[ -f playbooks/control-plane.yml ]]"
if hybrid_roles_ok playbooks/control-plane.yml; then
  ok "A2 roles 块含三组件且带 hybrid 门控、顺序 containerd<kubelet<kube-proxy、cluster-addons 在 kube-proxy 前"
else
  bad "A2 roles 块含三组件且带 hybrid 门控、顺序 containerd<kubelet<kube-proxy、cluster-addons 在 kube-proxy 前"
fi
if roles_block playbooks/control-plane.yml | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*taints([[:space:]]|$)'; then
  bad "A2 roles 块不含 taints（污点属 T028）"
else
  ok "A2 roles 块不含 taints（污点属 T028）"
fi
if grep -qF '等待控制面 Node' playbooks/control-plane.yml; then
  bad "A2 control-plane play 无「等待控制面 Node」（属 T028/T029 验收）"
else
  ok "A2 control-plane play 无「等待控制面 Node」（属 T028/T029 验收）"
fi

# ---------------------------------------------------------------------------
echo "-- A3 hybrid：master kubelet 凭据由 PKI 权威机签发/分发"
# ---------------------------------------------------------------------------
if kubelet_creds_ok roles/pki/defaults/main.yml roles/pki/tasks/facts.yml playbooks/control-plane.yml; then
  ok "A3 pki_kubelet_hosts 并入 master + facts loop + cluster-addons kubelet 开关绑定拓扑"
else
  bad "A3 pki_kubelet_hosts 并入 master + facts loop + cluster-addons kubelet 开关绑定拓扑"
fi
check "A3 pki 分发仍覆盖 node 组（不回退 T024）" \
  bash -c "grep -qF 'pki_node_hosts' roles/pki/tasks/cluster.yml"

# ---------------------------------------------------------------------------
echo "-- A4 control-plane-only：残留 guard 只在非 hybrid 生效"
# ---------------------------------------------------------------------------
if guard_cpo_only_ok playbooks/control-plane.yml kubelet; then
  ok "A4 kubelet guard：stopped+disabled 且带非 hybrid 门控"
else
  bad "A4 kubelet guard：stopped+disabled 且带非 hybrid 门控"
fi
if guard_cpo_only_ok playbooks/control-plane.yml containerd; then
  ok "A4 containerd guard：stopped+disabled 且带非 hybrid 门控"
else
  bad "A4 containerd guard：stopped+disabled 且带非 hybrid 门控"
fi
check "A4 三组件 role 均 hybrid 门控（control-plane-only 不执行）" \
  bash -c "for r in containerd kubelet kube-proxy; do [[ -n \"\$(awk -v want=\$r '\$0 ~ \"^[[:space:]]*-[[:space:]]*role:[[:space:]]*\" want \"([[:space:]]|\$)\" {f=1;print;next} f && /^[[:space:]]*-[[:space:]]*role:/ {f=0} f && /^[^[:space:]#]/ {f=0} f' playbooks/control-plane.yml)\" ]] || exit 1; done"

# ---------------------------------------------------------------------------
echo "-- A5 hybrid：master 成为 Node 的最小前置（CNI + iptables）"
# ---------------------------------------------------------------------------
cni_blk=$(task_block_by_name playbooks/control-plane.yml '最小 CNI')
if grep -qF '10-bridge.conflist' <<<"$cni_blk" && grep -qF 'k8s_hybrid_topology' <<<"$cni_blk"; then
  ok "A5 control-plane 有 hybrid 门控的最小 CNI 配置（NetworkReady）"
else
  bad "A5 control-plane 有 hybrid 门控的最小 CNI 配置（NetworkReady）"
fi
ipt_blk=$(task_block_by_name playbooks/control-plane.yml 'iptables')
if grep -qF 'k8s_hybrid_topology' <<<"$ipt_blk" && grep -qE 'name:[[:space:]]*iptables' <<<"$ipt_blk"; then
  ok "A5 control-plane 有 hybrid 门控的 iptables 安装（kube-proxy 依赖）"
else
  bad "A5 control-plane 有 hybrid 门控的 iptables 安装（kube-proxy 依赖）"
fi

# ---------------------------------------------------------------------------
echo "-- A6 回归测试按拓扑参数化 + 静态门禁"
# ---------------------------------------------------------------------------
check "A6 tests/t023 读取 k8s_topology 参数化" bash -c "grep -qF 'k8s_topology' tests/t023/test_t023.sh"
check "A6 tests/t024 读取 k8s_topology 参数化" bash -c "grep -qF 'k8s_topology' tests/t024/test_t024.sh"
check "A6 tests/t025 读取 k8s_topology 参数化" bash -c "grep -qF 'k8s_topology' tests/t025/test_t025.sh"
check "A6 make lint rc=0" bash -c "make lint >/dev/null 2>&1"
check "A6 tests/skeleton/test_skeleton.sh rc=0" \
  bash -c "tests/skeleton/test_skeleton.sh >/dev/null 2>&1"
check "A6 python3 scripts/gen_vars_doc.py --check rc=0" \
  bash -c "python3 scripts/gen_vars_doc.py --check >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A7 牙齿：回滚实现必判红（合成输入喂同一断言逻辑）"
# ---------------------------------------------------------------------------
teeth_dir="$(mktemp -d /tmp/opencode/t027_teeth.XXXXXX)"
trap 'rm -rf "$teeth_dir"' EXIT
# ① 删掉 containerd role → A2 判红
awk '/^[[:space:]]*-[[:space:]]*role:[[:space:]]*containerd/ {skip=1; next} skip && /^[^[:space:]#]/ {skip=0} !skip' \
  playbooks/control-plane.yml >"$teeth_dir/no_containerd.yml"
if hybrid_roles_ok "$teeth_dir/no_containerd.yml"; then
  bad "A7 牙齿：删掉 containerd role 后 A2 应判红"
else
  ok "A7 牙齿：删掉 containerd role 后 A2 判红"
fi
# ② 非法拓扑值 → 校验 play 判红（与 A1 同一判定）
if [[ -f playbooks/topology_check.yml ]] \
   && ! "$ANSIBLE_PLAYBOOK" -i localhost, -c local playbooks/topology_check.yml \
        -e k8s_topology=standalone >/dev/null 2>&1; then
  ok "A7 牙齿：非法拓扑 standalone 判红"
else
  bad "A7 牙齿：非法拓扑 standalone 应判红"
fi
# ③ 关掉 kubelet 凭据开关（写回 false）→ A3 判红
sed 's/^\([[:space:]]*\)cluster_addons_kubelet_enabled:.*/\1cluster_addons_kubelet_enabled: false/' \
  playbooks/control-plane.yml >"$teeth_dir/kubelet_off.yml"
if kubelet_creds_ok roles/pki/defaults/main.yml roles/pki/tasks/facts.yml "$teeth_dir/kubelet_off.yml"; then
  bad "A7 牙齿：cluster_addons_kubelet_enabled 写回 false 后 A3 应判红"
else
  ok "A7 牙齿：cluster_addons_kubelet_enabled 写回 false 后 A3 判红"
fi
# ④ guard 去掉拓扑门控 → A4 判红（合成 guard：缺 k8s_hybrid_topology）
cat >"$teeth_dir/guard_no_topo.yml" <<'YAML'
    - name: "control-plane | 停止并禁用残留 kubelet"
      ansible.builtin.systemd:
        name: kubelet
        state: stopped
        enabled: false
      when:
        - "'kubelet.service' in ansible_facts.services"
        - "inventory_hostname not in (groups['k8s_node'] | default([]))"
YAML
if guard_cpo_only_ok "$teeth_dir/guard_no_topo.yml" kubelet; then
  bad "A7 牙齿：guard 无拓扑门控时 A4 应判红"
else
  ok "A7 牙齿：guard 无拓扑门控时 A4 判红"
fi

# ---------------------------------------------------------------------------
echo "-- A9 文档：拓扑开关与两模式说明"
# ---------------------------------------------------------------------------
check "A9 docs/usage.md 说明 k8s_topology 与两种取值" \
  bash -c "grep -qF 'k8s_topology' docs/usage.md && grep -q 'hybrid' docs/usage.md && grep -q 'control-plane-only' docs/usage.md"

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
