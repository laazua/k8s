#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE -- "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_not() { local n="$1" f="$2" p="$3"; if grep -qE -- "$p" "$f"; then echo "  FAIL $n"; FAIL=$((FAIL+1)); else echo "  PASS $n"; PASS=$((PASS+1)); fi; }

echo "-- A1 defaults 不再默认 admin.conf source"
check_grep "kube-proxy 默认 embedded 模式" roles/kube-proxy/defaults/main.yml '^kube_proxy_kubeconfig_source_mode: embedded'
check_grep "kube-proxy 用户 system:kube-proxy" roles/kube-proxy/defaults/main.yml '^kube_proxy_kubeconfig_user: "system:kube-proxy"'
check_grep "kube-proxy cert 路径变量" roles/kube-proxy/defaults/main.yml '^kube_proxy_client_cert_file:'
check_grep "kube-proxy key 路径变量" roles/kube-proxy/defaults/main.yml '^kube_proxy_client_key_file:'

echo "-- A2 PKI 签发 kube-proxy 客户端证书"
check_grep "pki_certs 含 kube-proxy" roles/pki/defaults/main.yml 'name: kube-proxy'
check_grep "kube-proxy CN=system:kube-proxy" roles/pki/defaults/main.yml 'common_name:.*system:kube-proxy'
check_grep "kube-proxy O=system:node-proxier" roles/pki/defaults/main.yml 'organization:.*system:node-proxier'
check_grep "kube-proxy clientAuth" roles/pki/defaults/main.yml 'extended_key_usage: clientAuth'

echo "-- A3 分发到节点"
check_grep "cluster_target 节点同步含 kube-proxy cert" roles/pki/tasks/cluster_target.yml 'kube-proxy.crt|kube-proxy.*cert'
check_grep "cluster_target 节点同步含 kube-proxy key" roles/pki/tasks/cluster_target.yml 'kube-proxy.key|kube-proxy.*key'

echo "-- A4 RBAC 最小权限"
check_grep "rbac 含 kube-proxy 绑定" roles/cluster-addons/templates/rbac.yaml.j2 'kube-proxy|system:node-proxier'
check_grep "rbac 绑定 system:kube-proxy 用户" roles/cluster-addons/templates/rbac.yaml.j2 'name: system:kube-proxy|system:kube-proxy'
check_grep "rbac 引用 system:node-proxier ClusterRole" roles/cluster-addons/templates/rbac.yaml.j2 'name: system:node-proxier'

echo "-- A5 kubeconfig 渲染/权限"
check_grep "kubeconfig 模板存在 server" roles/kube-proxy/templates/kube-proxy.conf.j2 'server:'
check_grep "kubeconfig_file 任务 mode 0600" roles/kube-proxy/tasks/kubeconfig_file.yml 'mode:.*kube_proxy_kubeconfig_mode|0600'

echo "-- A6 文档"
check_grep "usage 提到 kube-proxy 专用凭据" docs/usage.md 'system:kube-proxy|kube-proxy.*专用|kube-proxy.*最小权限'

echo ""
echo "T060 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
