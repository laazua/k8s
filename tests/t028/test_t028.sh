#!/usr/bin/env bash
# =============================================================================
#  T028 控制面污点与调度隔离（业务只落 node）
#
#  TDD：先红后绿。实现前运行，A1/A2/A8 部分必须 FAIL。
#
#  用法:
#    tests/t028/test_t028.sh              # 静态 + 本地功能断言
#    tests/t028/test_t028.sh -h|--help
#
#  覆盖（契约 T028 A1-A3,A7,A8；A4-A6 真机留证）：
#    A1 hybrid 下 taints 经 site.yml/taints.yml 编排；control-plane.yml 仍无 taints
#    A2 control-plane-only 不产生/等待 master Node 污点任务（拓扑守卫）
#    A3 taints defaults 正确（NoSchedule、control-plane key、空值、label 开启）
#    A7 回归：t023/t025/t027 + lint/skeleton/full_flow static/syntax/varsdoc
#    A8 牙齿：删守卫/删 site 导入/改 effect → 判红
#  输出协议：PASS/FAIL 逐条 + RESULT/PASS/FAIL/SKIP 汇总
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

for a in "$@"; do
  case "$a" in
    -h|--help) sed -n '2,22p' "$0"; exit 0 ;;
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

roles_block() {
  awk '
    /^[[:space:]]*roles:[[:space:]]*$/ { in_roles=1; next }
    in_roles && /^[^[:space:]#]/ { in_roles=0 }
    in_roles { print }
  ' "$1"
}

site_wires_taints() {
  local f="$1"
  [[ -f "$f" ]] || return 1
  grep -qE 'import_playbook:[[:space:]]*taints\.yml' "$f"
}

taints_playbook_guarded() {
  local f="$1"
  [[ -f "$f" ]] || return 1
  grep -qE 'k8s_hybrid_topology' "$f" || return 1
  grep -qE 'meta:[[:space:]]*end_play|when:[[:space:]]*not[[:space:]]*\(?k8s_hybrid_topology' "$f" || return 1
}

taints_role_guarded() {
  local f="$1"
  [[ -f "$f" ]] || return 1
  grep -qE 'k8s_hybrid_topology' "$f" || return 1
}

echo "== T028 控制面污点与调度隔离（业务只落 node）=="

echo "-- A1 hybrid：taints 经 Ansible 编排，control-plane.yml 仍无 taints"
check "A1 playbooks/taints.yml 存在" bash -c "[[ -f playbooks/taints.yml ]]"
check "A1 taints.yml 编排 taints role" \
  bash -c "grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*taints([[:space:]]|\$)' playbooks/taints.yml"
check "A1 taints.yml 目标为 k8s_master" \
  bash -c "grep -q 'hosts: k8s_master' playbooks/taints.yml"
if site_wires_taints playbooks/site.yml; then
  ok "A1 site.yml import taints.yml（hybrid deploy 自动应用污点）"
else
  bad "A1 site.yml import taints.yml（hybrid deploy 自动应用污点）"
fi
if roles_block playbooks/control-plane.yml | grep -qE '^[[:space:]]*-[[:space:]]*role:[[:space:]]*taints([[:space:]]|$)'; then
  bad "A1 control-plane.yml roles 块不含 taints（T023 A11 不回退）"
else
  ok "A1 control-plane.yml roles 块不含 taints（T023 A11 不回退）"
fi

echo "-- A2 control-plane-only 不产生/等待 master Node 污点任务"
if taints_playbook_guarded playbooks/taints.yml; then
  ok "A2 taints.yml 有 hybrid 拓扑守卫（非 hybrid end_play/skip）"
else
  bad "A2 taints.yml 有 hybrid 拓扑守卫（非 hybrid end_play/skip）"
fi
if taints_role_guarded roles/taints/tasks/main.yml; then
  ok "A2 roles/taints/tasks/main.yml 有 hybrid 拓扑守卫"
else
  bad "A2 roles/taints/tasks/main.yml 有 hybrid 拓扑守卫"
fi
guard_before_role() {
  local f="$1"
  awk '
    /k8s_hybrid_topology/ && /end_play|not/ { guard=NR }
    /role:[[:space:]]*taints/ { role=NR }
    END { exit !(guard && role && guard < role) }
  ' "$f"
}
if guard_before_role playbooks/taints.yml; then
  ok "A2 taints.yml 拓扑守卫位于 taints role 之前（不进入等待/打污点）"
else
  bad "A2 taints.yml 拓扑守卫位于 taints role 之前（不进入等待/打污点）"
fi
if grep -B5 -A20 'meta: end_play' playbooks/taints.yml | grep -qE 'k8s_hybrid_topology'; then
  ok "A2 end_play 守卫与 k8s_hybrid_topology 关联"
else
  bad "A2 end_play 守卫与 k8s_hybrid_topology 关联"
fi

echo "-- A3 taints defaults 正确"
check "A3 taint key = node-role.kubernetes.io/control-plane" \
  bash -c "grep -qE '^taints_control_plane_taint_key:[[:space:]]*node-role.kubernetes.io/control-plane' roles/taints/defaults/main.yml"
check "A3 taint effect = NoSchedule" \
  bash -c "grep -qE '^taints_control_plane_taint_effect:[[:space:]]*NoSchedule' roles/taints/defaults/main.yml"
check "A3 taint value 为空串" \
  bash -c "grep -qE '^taints_control_plane_taint_value:[[:space:]]*\"\"' roles/taints/defaults/main.yml"
check "A3 manage_label 默认开启" \
  bash -c "grep -qE '^taints_manage_label:[[:space:]]*true' roles/taints/defaults/main.yml"
check "A3 manage_taint 默认开启" \
  bash -c "grep -qE '^taints_manage_taint:[[:space:]]*true' roles/taints/defaults/main.yml"
check "A3 label key = node-role.kubernetes.io/control-plane" \
  bash -c "grep -qE '^taints_control_plane_label_key:[[:space:]]*node-role.kubernetes.io/control-plane' roles/taints/defaults/main.yml"

echo "-- A7 回归"
check "A7 bash tests/t023/test_t023.sh rc=0" bash -c "bash tests/t023/test_t023.sh >/dev/null 2>&1"
check "A7 bash tests/t025/test_t025.sh rc=0" bash -c "bash tests/t025/test_t025.sh >/dev/null 2>&1"
check "A7 bash tests/t027/test_t027.sh rc=0" bash -c "bash tests/t027/test_t027.sh >/dev/null 2>&1"
check "A7 make lint rc=0" bash -c "make lint >/dev/null 2>&1"
check "A7 tests/skeleton/test_skeleton.sh rc=0" bash -c "tests/skeleton/test_skeleton.sh >/dev/null 2>&1"
check "A7 full_flow.sh --static-only rc=0" bash -c "bash tests/e2e/full_flow.sh --static-only >/dev/null 2>&1"
check "A7 make syntax INVENTORY=inventory/hosts.ini rc=0" \
  bash -c "make syntax INVENTORY=inventory/hosts.ini >/dev/null 2>&1"
check "A7 python3 scripts/gen_vars_doc.py --check rc=0" \
  bash -c "python3 scripts/gen_vars_doc.py --check >/dev/null 2>&1"

echo "-- A8 牙齿：回滚实现必判红"
teeth_dir="$(mktemp -d /tmp/opencode/t028_teeth.XXXXXX)"
trap 'rm -rf "$teeth_dir"' EXIT

grep -v 'import_playbook:[[:space:]]*taints\.yml' playbooks/site.yml >"$teeth_dir/site_no_taints.yml"
if site_wires_taints "$teeth_dir/site_no_taints.yml"; then
  bad "A8 牙齿：site.yml 删 taints import 后 A1 应判红"
else
  ok "A8 牙齿：site.yml 删 taints import 后 A1 判红"
fi

grep -v 'k8s_hybrid_topology\|end_play' playbooks/taints.yml >"$teeth_dir/taints_no_guard.yml"
if taints_playbook_guarded "$teeth_dir/taints_no_guard.yml"; then
  bad "A8 牙齿：taints.yml 删拓扑守卫后 A2 应判红"
else
  ok "A8 牙齿：taints.yml 删拓扑守卫后 A2 判红"
fi

grep -v 'k8s_hybrid_topology' roles/taints/tasks/main.yml >"$teeth_dir/taints_main_no_guard.yml"
if taints_role_guarded "$teeth_dir/taints_main_no_guard.yml"; then
  bad "A8 牙齿：roles/taints/tasks/main.yml 删拓扑守卫后 A2 应判红"
else
  ok "A8 牙齿：roles/taints/tasks/main.yml 删拓扑守卫后 A2 判红"
fi

sed 's/^taints_control_plane_taint_effect:[[:space:]]*NoSchedule/taints_control_plane_taint_effect: PreferNoSchedule/' \
  roles/taints/defaults/main.yml >"$teeth_dir/defaults_bad_effect.yml"
if grep -qE '^taints_control_plane_taint_effect:[[:space:]]*NoSchedule' "$teeth_dir/defaults_bad_effect.yml"; then
  bad "A8 牙齿：effect 改为 PreferNoSchedule 后 A3 应判红"
else
  ok "A8 牙齿：effect 改为 PreferNoSchedule 后 A3 判红"
fi

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
