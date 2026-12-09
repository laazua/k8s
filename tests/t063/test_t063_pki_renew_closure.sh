#!/usr/bin/env bash
# T063 · 证书续签闭环（检查->续签->分发->重启）静态断言
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE -- "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_not() { local n="$1" f="$2" p="$3"; if grep -qE -- "$p" "$f"; then echo "  FAIL $n"; FAIL=$((FAIL+1)); else echo "  PASS $n"; PASS=$((PASS+1)); fi; }

MK=Makefile
CT=roles/pki/tasks/cluster_target.yml
CL=roles/pki/tasks/cluster.yml
MN=roles/pki/tasks/main.yml
DOC=docs/usage.md

echo "-- A1 Makefile pki-renew 闭环入口（薄封装 + 组件 tags）"
check_grep "pki-renew 目标存在" "$MK" '^pki-renew:'
RENEW_RECIPE=$(awk '/^pki-renew:/{f=1} f{print; if(NR>1 && /^[a-zA-Z0-9_.-]+:/ && $0 !~ /^pki-renew:/) exit}' "$MK")
RENEW_TAGS=$(echo "$RENEW_RECIPE" | grep -E -- '--tags' | head -1)
echo "$RENEW_RECIPE" | grep -qE 'site\.yml' && { echo "  PASS pki-renew 调 site.yml"; PASS=$((PASS+1)); } || { echo "  FAIL pki-renew 调 site.yml"; FAIL=$((FAIL+1)); }
echo "$RENEW_TAGS" | grep -qE '(^|[ ,])pki(,| |$)' && { echo "  PASS pki-renew 含 pki tag"; PASS=$((PASS+1)); } || { echo "  FAIL pki-renew 含 pki tag"; FAIL=$((FAIL+1)); }
echo "$RENEW_TAGS" | grep -qE 'etcd' && { echo "  PASS pki-renew 含 etcd tag"; PASS=$((PASS+1)); } || { echo "  FAIL pki-renew 含 etcd tag"; FAIL=$((FAIL+1)); }
echo "$RENEW_TAGS" | grep -qE 'kube-apiserver' && { echo "  PASS pki-renew 含 kube-apiserver tag"; PASS=$((PASS+1)); } || { echo "  FAIL pki-renew 含 kube-apiserver tag"; FAIL=$((FAIL+1)); }
echo "$RENEW_TAGS" | grep -qE 'kube-controller-manager' && { echo "  PASS pki-renew 含 kube-controller-manager tag"; PASS=$((PASS+1)); } || { echo "  FAIL pki-renew 含 kube-controller-manager tag"; FAIL=$((FAIL+1)); }
echo "$RENEW_TAGS" | grep -qE 'kube-scheduler' && { echo "  PASS pki-renew 含 kube-scheduler tag"; PASS=$((PASS+1)); } || { echo "  FAIL pki-renew 含 kube-scheduler tag"; FAIL=$((FAIL+1)); }
echo "$RENEW_TAGS" | grep -qE 'kubelet' && { echo "  PASS pki-renew 含 kubelet tag"; PASS=$((PASS+1)); } || { echo "  FAIL pki-renew 含 kubelet tag"; FAIL=$((FAIL+1)); }
echo "$RENEW_TAGS" | grep -qE 'kube-proxy' && { echo "  PASS pki-renew 含 kube-proxy tag"; PASS=$((PASS+1)); } || { echo "  FAIL pki-renew 含 kube-proxy tag"; FAIL=$((FAIL+1)); }
check_grep "pki-check 目标保留" "$MK" '^pki-check:'
check_grep "pki-renew 保留 force_regen 透传" "$MK" 'PKI_FORCE_REGEN'

echo "-- A2 master sync 分发后受影响组件重启清单（有门控）"
check_grep "master scope 重启 apiserver" "$CT" 'name:.*kube-apiserver'
check_grep "master scope 重启 kube-controller-manager" "$CT" 'name:.*kube-controller-manager'
check_grep "master scope 重启 kube-scheduler" "$CT" 'name:.*kube-scheduler'
check_grep "master scope 重启 etcd" "$CT" 'name:.*etcd'
# kubelet restart must exist in master scope (not only node scope)
if python3 - <<'PY2'
t=open("roles/pki/tasks/cluster_target.yml").read()
blocks=t.split('- name:')
master_kubelet=any("kubelet" in b.lower() and "pki_target_scope == 'master'" in b and "state: restarted" in b for b in blocks)
raise SystemExit(0 if master_kubelet else 1)
PY2
then echo "  PASS master scope 含 kubelet 重启(带 master 门控)"; PASS=$((PASS+1)); else echo "  FAIL master scope 含 kubelet 重启(带 master 门控)"; FAIL=$((FAIL+1)); fi
if python3 - <<'PY2'
t=open("roles/pki/tasks/cluster_target.yml").read()
blocks=t.split('- name:')
master_proxy=any("kube-proxy" in b.lower() and "pki_target_scope == 'master'" in b and "state: restarted" in b for b in blocks)
raise SystemExit(0 if master_proxy else 1)
PY2
then echo "  PASS master scope 含 kube-proxy 重启(带 master 门控)"; PASS=$((PASS+1)); else echo "  FAIL master scope 含 kube-proxy 重启(带 master 门控)"; FAIL=$((FAIL+1)); fi
check_grep "重启受 sync 门控" "$CT" 'pki_target_needs_sync \| bool'
check_grep "重启受服务存在门控(not-found)" "$CT" 'not-found'

echo "-- A3 node sync 重启清单"
if python3 - <<'PY2'
t=open("roles/pki/tasks/cluster_target.yml").read()
blocks=t.split('- name:')
node_kubelet=any("kubelet" in b.lower() and "pki_target_scope == 'node'" in b and "state: restarted" in b for b in blocks)
node_proxy=any("kube-proxy" in b.lower() and "pki_target_scope == 'node'" in b and "state: restarted" in b for b in blocks)
raise SystemExit(0 if (node_kubelet and node_proxy) else 1)
PY2
then echo "  PASS node scope 重启 kubelet+kube-proxy(带 node 门控)"; PASS=$((PASS+1)); else echo "  FAIL node scope 重启 kubelet+kube-proxy(带 node 门控)"; FAIL=$((FAIL+1)); fi

echo "-- A4 authority 变更触发控制面重启（非仅 SAN 漂移）"
check_grep "authority 侧变更标记初始化/设置" "$MN" 'pki_any_cert_changed'
check_grep "authority 变更门控存在" "$CL" 'pki_any_cert_changed'
check_grep "authority 侧重启 apiserver（证书文件直读）" "$CL" 'kube-apiserver'
# kubeconfig 消费者：cm/scheduler 通过角色刷新+重启（kubeconfig 变更通知）
check_grep "controller-manager kubeconfig 变更触发重启" roles/kube-controller-manager/tasks/config.yml 'kube_apiserver_kubeconfigs_changed'
check_grep "scheduler kubeconfig 变更触发重启" roles/kube-scheduler/tasks/config.yml 'kube_apiserver_kubeconfigs_changed'

echo "-- A5 docs 可执行闭环（检查->续签->分发->重启->验证）"
check_grep "docs 含 pki-check 检查" "$DOC" 'pki-check|pki_cert_check\.sh'
check_grep "docs 含 make pki-renew" "$DOC" 'make pki-renew'
check_grep "docs 含 PKI_FORCE_REGEN" "$DOC" 'PKI_FORCE_REGEN|pki_force_regen'
check_grep "docs 含备份提示" "$DOC" '备份'
check_grep "docs 含维护窗口提示" "$DOC" '维护窗口'
check_grep "docs 含滚动重启/顺序说明" "$DOC" '滚动重启|重启顺序|先.*etcd'
check_grep "docs 含验证步骤" "$DOC" 'kubectl get nodes|pki-check|验证'
check_grep "docs 含分发/受影响组件说明" "$DOC" 'kubelet|kube-proxy|apiserver|etcd'

echo ""
echo "T063 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
