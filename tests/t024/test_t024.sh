#!/usr/bin/env bash
# =============================================================================
#  T024 真机 PKI 集群一致性 · 静态验收脚本（TDD 先红后绿）
#
#  用法:
#    tests/t024/test_t024.sh              # 全量静态断言
#    tests/t024/test_t024.sh -h|--help    # 打印本头部
#
#  契约 A1–A14（A8–A13 为真机手工证据，见 contracts/T024.md）：
#    A1 CA 单一来源：pki role 有权威机判定，生成任务受 pki_is_authority 门控
#    A2 幂等分发：cluster.yml 由 main.yml 引入，循环 [k8s_master]，按内容 copy 且收敛才写
#    A3 node 凭据分发：cluster 同步范围覆盖 node 的 kubelet cert/key + CA；node play 分发 kube-proxy kubeconfig
#    A4 收敛前备份：pki 目录 + etcd 数据目录备份任务带 when 收敛 + creates
#    A5 不降低 TLS：全仓无 --validate=false / insecure-skip-tls-verify / --insecure
#    A6 T023 不回退（按 k8s_topology：hybrid 显式装配 kubelet / control-plane-only 不装配）
#    A7 门禁：lint / skeleton / full_flow static / syntax / varsdoc
#    A14 牙齿：合成输入喂给 A1/A3 的判定逻辑时必须判红
#
#  输出协议：PASS/FAIL 逐条 + RESULT/PASS/FAIL/SKIP 汇总
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

for a in "$@"; do
  case "$a" in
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

echo "== T024 真机 PKI 集群一致性（静态断言）=="

# ---------------------------------------------------------------------------
echo "-- A1 CA 单一来源（权威机生成，禁止每台各签各的）"
# ---------------------------------------------------------------------------
check "A1 测试脚本自身 bash -n rc=0" bash -c "bash -n tests/t024/test_t024.sh"
check "A1 pki defaults 声明 pki_authority_host" \
  bash -c "grep -qE '^pki_authority_host:' roles/pki/defaults/main.yml"
check "A1 pki facts 计算 pki_is_authority" \
  bash -c "grep -q 'pki_is_authority' roles/pki/tasks/facts.yml"
if grep -qF 'pki_is_authority' roles/pki/tasks/main.yml \
   && grep -qE 'when:.*pki_is_authority' roles/pki/tasks/main.yml; then
  ok "A1 pki main.yml 的 CA/leaf 生成 include 受 pki_is_authority 门控"
else
  bad "A1 pki main.yml 的 CA/leaf 生成 include 受 pki_is_authority 门控"
fi

# ---------------------------------------------------------------------------
echo "-- A2 幂等分发（权威机 → 所有 master）"
# ---------------------------------------------------------------------------
check "A2 roles/pki/tasks/cluster.yml 存在" bash -c "[[ -f roles/pki/tasks/cluster.yml ]]"
check "A2 main.yml 在生成之后、verify 之前引入 cluster.yml" bash -c "python3 - <<'PY'
p='roles/pki/tasks/main.yml'
s=open(p,encoding='utf-8').read()
i_cluster=s.find('cluster.yml')
i_verify=s.find('verify.yml')
i_cert=s.find('cert.yml')
print(i_cluster, i_cert, i_verify)
raise SystemExit(0 if 0 < i_cert < i_cluster < i_verify else 1)
PY"
check "A2 cluster.yml 循环 k8s_master 组（目标含全部 master）" \
  bash -c "grep -qE \"groups\\[pki_master_group\\]\" roles/pki/tasks/cluster.yml"
check "A2 cluster.yml 按内容分发（slurp + b64decode，非 ssh/scp 拼接）" \
  bash -c "grep -q 'ansible.builtin.slurp' roles/pki/tasks/cluster.yml && grep -q 'b64decode' roles/pki/tasks/cluster_target.yml"
check "A2 cluster_target.yml 仅在收敛时写入（when pki_target_needs_sync）" \
  bash -c "grep -qF 'pki_target_needs_sync' roles/pki/tasks/cluster_target.yml"

# ---------------------------------------------------------------------------
echo "-- A3 node 凭据由控制面分发"
# ---------------------------------------------------------------------------
check 'A3 cluster.yml 循环 node 组（pki_node_hosts）' \
  bash -c "grep -qF 'pki_node_hosts' roles/pki/tasks/cluster.yml"
check "A3 cluster_target.yml 按节点裁剪凭据（kubelet/<node>.crt|.key + CA）" \
  bash -c "grep -qF 'pki_kubelet_cert_items' roles/pki/tasks/cluster_target.yml && grep -qF 'kubelet/' roles/pki/tasks/cluster_target.yml"
check "A3 node.yml 从权威机分发 kube-proxy kubeconfig" \
  bash -c "grep -qF 'pki_authority_host' playbooks/node.yml && grep -qF 'admin.conf' playbooks/node.yml"

# ---------------------------------------------------------------------------
echo "-- A4 收敛前备份 + 回滚说明"
# ---------------------------------------------------------------------------
check "A4 cluster_target.yml 收敛前 include 备份任务" \
  bash -c "grep -qF 'cluster_backup.yml' roles/pki/tasks/cluster_target.yml"
check "A4 cluster_backup.yml 备份 PKI 与 etcd 数据目录" \
  bash -c "grep -qF 'pki_dir' roles/pki/tasks/cluster_backup.yml && grep -qF 'pki_cluster_etcd_data_dir' roles/pki/tasks/cluster_backup.yml"
check "A4 备份带 creates（幂等）且 when 收敛" \
  bash -c "grep -qF 'creates:' roles/pki/tasks/cluster_backup.yml && grep -qF 'pki_target_needs_sync' roles/pki/tasks/cluster_backup.yml"
check "A4 契约含回滚步骤" \
  bash -c "grep -qF '回滚' docs/harness/state/contracts/T024.md"

# ---------------------------------------------------------------------------
echo "-- A5 不降低 TLS 安全"
# ---------------------------------------------------------------------------
if grep -rInE -- '--validate=false|insecure-skip-tls-verify|--insecure( |$)' \
     roles/ playbooks/ inventory/ 2>/dev/null | grep -v 'README.md' | grep -q .; then
  bad "A5 全仓无 TLS 校验绕过"
else
  ok "A5 全仓无 TLS 校验绕过"
fi

# ---------------------------------------------------------------------------
echo "-- A6 T023 成果不回退（按 k8s_topology 参数化）"
# ---------------------------------------------------------------------------
TOPO="$(sed -nE 's/^k8s_topology:[[:space:]]*"?([^"#]*)"?.*/\1/p' inventory/group_vars/all/main.yml 2>/dev/null | head -1)"
if [[ "$TOPO" == "hybrid" ]]; then
  check "A6(hybrid) control-plane 显式装配 kubelet role 且带 hybrid 门控" \
    bash -c "grep -qE '^\s*- role: kubelet' playbooks/control-plane.yml && grep -qF 'k8s_hybrid_topology' playbooks/control-plane.yml"
else
  check "A6(control-plane-only) control-plane 无 kubelet role" \
    bash -c "! grep -qE '^\s*- role: kubelet' playbooks/control-plane.yml"
fi
check "A6 control-plane 无 taints role" \
  bash -c "! grep -qE '^\s*- role: taints' playbooks/control-plane.yml"
check "A6 control-plane 无「等待控制面 Node」" \
  bash -c "! grep -qF '等待控制面 Node' playbooks/control-plane.yml"
check "A6 master kubelet guard 保留" \
  bash -c "grep -qF \"'kubelet.service' in ansible_facts.services\" playbooks/control-plane.yml"
check "A6 tests/t023 存在" bash -c "[[ -f tests/t023/test_t023.sh ]]"

# ---------------------------------------------------------------------------
echo "-- A7 静态门禁不回退"
# ---------------------------------------------------------------------------
check "A7 make lint rc=0" bash -c "make lint >/dev/null 2>&1"
check "A7 tests/skeleton/test_skeleton.sh rc=0" \
  bash -c "tests/skeleton/test_skeleton.sh >/dev/null 2>&1"
check "A7 full_flow --static-only rc=0" \
  bash -c "bash tests/e2e/full_flow.sh --static-only >/dev/null 2>&1"
check "A7 make syntax rc=0" \
  bash -c "make syntax INVENTORY=inventory/hosts.ini >/dev/null 2>&1"
check "A7 gen_vars_doc --check rc=0" \
  bash -c "python3 scripts/gen_vars_doc.py --check >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A14 牙齿（合成输入喂给同一判定逻辑必须判红）"
# ---------------------------------------------------------------------------
teeth_dir="$(mktemp -d /tmp/opencode/t024_teeth.XXXXXX)"
trap 'rm -rf "$teeth_dir"' EXIT
# 去掉 authority 门控的合成 main.yml，A1 的第二条断言必须红
cat >"$teeth_dir/main_bad.yml" <<'YAML'
- name: "pki:ca | 生成/维护 CA（自签）"
  ansible.builtin.include_tasks: ca.yml
YAML
if grep -qF 'pki_is_authority' "$teeth_dir/main_bad.yml"; then
  bad "A14 牙齿：无 authority 门控的合成 main.yml 应判红"
else
  ok "A14 牙齿：无 authority 门控的合成 main.yml 判红"
fi
# 把 node 凭据范围误写成 master 的合成片段，A3 必须红
cat >"$teeth_dir/target_bad.yml" <<'YAML'
pki_sync_paths: "{{ pki_expected_paths }}"
pki_target_scope: master
YAML
if grep -qF 'pki_kubelet_cert_items' "$teeth_dir/target_bad.yml"; then
  bad "A14 牙齿：把 node 范围写成 master 的合成片段应判红"
else
  ok "A14 牙齿：把 node 范围写成 master 的合成片段判红"
fi

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
