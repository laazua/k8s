#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2
pass_count=0; fail=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
check_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }

echo "== T047 taints/clusterDNS 幂健壮性 =="
check "taints.yml 包含 kubectl role" grep -qE 'role:[[:space:]]*kubectl' playbooks/taints.yml
check "node.yml kube-dns 读取不静默吞错（不再 failed_when false）" \
  bash -c "awk '/node \\| 读取 kube-dns service clusterIP/{found=1} found && /tags:.*node:kube-dns/{print; exit} found{print}' playbooks/node.yml | grep -q 'failed_when: node_kube_dns_ip.rc != 0'"
check_not "node.yml kube-dns 读取不再 failed_when: false" \
  bash -c "awk '/node \\| 读取 kube-dns service clusterIP/{found=1} found && /tags:.*node:kube-dns/{print; exit} found{print}' playbooks/node.yml | grep -q 'failed_when: false'"
check "node.yml 仍委托 master 读取 kube-dns" \
  bash -c "awk '/node \\| 读取 kube-dns service clusterIP/{found=1} found && /tags:.*node:kube-dns/{print; exit} found{print}' playbooks/node.yml | grep -q 'delegate_to:'"
check "clusterDNS 仍有 kube-dns IP guard（模板化）" \
  bash -c "grep -q 'node_kube_dns_ip.stdout | default' playbooks/node.yml"
check_not "node.yml 不再用 blockinfile 写 clusterDNS（避免模板振荡非幂等）" \
  bash -c "grep -q 'ansible.builtin.blockinfile' playbooks/node.yml"
check "kubelet 模板支持 clusterDNS 变量渲染" \
  bash -c "grep -q 'kubelet_cluster_dns' roles/kubelet/templates/kubelet-config.yaml.j2"

echo ""
printf 'T047 结果: %d PASS, %d FAIL\n' "$pass_count" "$fail"
[[ "$fail" -eq 0 ]]
