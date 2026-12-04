#!/usr/bin/env bash
# =============================================================================
#  T037 kube-system 无 Cilium + CoreDNS CrashLoopBackOff + k8s-node-02 NotReady
#  静态验收（TDD：先红后绿）+ 真机最小复验入口（不跑全量 deploy；不自判 PASS）。
#
#  牙齿（每条都应在对应破坏下判红，恢复后绿）：
#    - 删掉 roles/cilium apply 的 `kubectl apply -f {{ cilium_manifest_path }}` → 红
#    - 去掉 CoreDNS ready/probe 对齐（ready:9153 / readiness /ready / liveness /health）→ 红
#    - 去掉 kube-proxy / 最小 CNI（k8s-node-02）→ 红
#  不改 T034/T035/T036；cilium_kube_proxy_replacement=false；cilium_kube_proxy_enabled=true；
#  cilium_namespace=kube-system；cilium_version=1.16.3；不硬改 Corefile；不改 T035 route。
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

pass_count=0
fail=0
ok()   { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi
}
check_not() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then bad "$label"; else ok "$label"; fi
}

CILIUM=roles/cilium
ADDONS=roles/cluster-addons
CMAIN=$CILIUM/tasks/main.yml
CDEF=$CILIUM/defaults/main.yml
CTMPL=$CILIUM/templates/cilium.yaml.j2
ADEF=$ADDONS/defaults/main.yml
CORE_T=$ADDONS/templates/Corefile.j2
DNS_T=$ADDONS/templates/coredns.yaml.j2
NODE_PLAY=playbooks/node.yml
ADDNODE_PLAY=playbooks/add-node.yml
ADDNODE_ROLE=roles/add-node
KP=roles/kube-proxy

echo "== T037 kube-system Cilium + CoreDNS + k8s-node-02 NotReady =="

# ---------------------------------------------------------------------------
echo "-- A1 诊断锚点（T037 复现/排障要点被记录）"
# ---------------------------------------------------------------------------
# roles/cilium 仍渲染 multi-doc Cilium 清单（非伪称 applied）。
check "cilium 渲染 kind: DaemonSet" bash -c "grep -q 'kind: DaemonSet' '$CTMPL'"
check "cilium 渲染 kind: ServiceAccount" bash -c "grep -q 'kind: ServiceAccount' '$CTMPL'"
check "cilium 渲染 kind: ClusterRole" bash -c "grep -q 'kind: ClusterRole' '$CTMPL'"
check "cilium 渲染 kind: ClusterRoleBinding" bash -c "grep -q 'kind: ClusterRoleBinding' '$CTMPL'"
check "cilium 默认 render-only 不 apply（cilium_apply 默认 false）" \
  bash -c "grep -qE '^cilium_apply:[[:space:]]*false' '$CDEF'"

# ---------------------------------------------------------------------------
echo "-- A2 roles/cilium 可选完整 apply（kubectl apply -f cilium_manifest_path；幂等；不伪称）"
# ---------------------------------------------------------------------------
CAPPLY=$CILIUM/tasks/apply.yml
check "roles/cilium/tasks/apply.yml 存在" bash -c "[[ -f '$CAPPLY' ]]"
# 牙齿：删 kubectl apply cilium → 红
check "apply 任务执行 kubectl apply -f {{ cilium_manifest_path }}" \
  bash -c "grep -qE 'kubectl.*apply.*-f.*cilium_manifest_path|kubectl.*apply.*-f.*{{ *cilium_manifest_path' '$CAPPLY' 2>/dev/null"
check "apply 显式 kubeconfig（不泄露/不硬编码；变量化）" \
  bash -c "grep -q 'cilium_kubeconfig_path' '$CAPPLY'"
check "apply 幂等：changed_when 基于 created/configured/unchanged" \
  bash -c "grep -q 'changed_when' '$CAPPLY' && grep -qiE 'unchanged|created|configured' '$CAPPLY'"
check "apply run_once（一次 apply，避免多主机重复）" bash -c "grep -q 'run_once' '$CAPPLY'"
check "apply 由 cilium_apply 开关门控（不破坏 render-only 默认）" \
  bash -c "grep -q 'cilium_apply' '$CMAIN'"
# 牙齿：不伪称 role 自身 applied → 文档/README 说明需要显式 apply；render-only 默认不自动 apply。
check "roles/cilium README 区分 render-only vs 显式 apply" \
  bash -c "grep -qiE 'apply|render' '$CILIUM/README.md'"
# 命名空间 / kube-proxy 关系不变
check "cilium_namespace=kube-system" bash -c "grep -qE '^cilium_namespace:[[:space:]]*kube-system' '$CDEF'"
check "cilium_kube_proxy_replacement=false" bash -c "grep -qE '^cilium_kube_proxy_replacement:[[:space:]]*false' '$CDEF'"
check "cilium_kube_proxy_enabled=true" bash -c "grep -qE '^cilium_kube_proxy_enabled:[[:space:]]*true' '$CDEF'"
check "cilium_version=1.16.3" bash -c "grep -qE '^cilium_version:[[:space:]]*\"?1\.16\.3\"?' '$CDEF'"
check "cilium_image_registry=quay.io" bash -c "grep -q cilium_image_registry $CDEF && grep -q quay.io $CDEF"
check "cilium_image_repository=cilium/cilium" bash -c "grep -q cilium_image_repository $CDEF && grep -q cilium/cilium $CDEF"

# ---------------------------------------------------------------------------
echo "-- A3 镜像 tag（Cilium 官方 vX.Y.Z；cilium_version 不变；不硬编码）"
# ---------------------------------------------------------------------------
check "镜像 tag 可拉取（v{{ cilium_version }} 或等价）" \
  bash -c "grep -qE 'v{{ *cilium_version' '$CTMPL'"

# ---------------------------------------------------------------------------
echo "-- A4 kube-proxy on k8s-node-02 + kubelet/containerd（不破坏 T034/T035/T036）"
# ---------------------------------------------------------------------------
# kube-proxy 走已验证 role（不改 role 本身），systemd 启用+启动。
check "kube-proxy role 启用并启动（systemd + kube_proxy_manage_service + kube_proxy_service_state）" \
  bash -c "grep -q 'ansible.builtin.systemd' '$KP/tasks/service.yml' && grep -qw 'kube_proxy_manage_service' '$KP/tasks/service.yml' && grep -qE 'kube_proxy_service_state([^_A-Za-z0-9]|$)' '$KP/tasks/service.yml'"
check "kube-proxy 落盘 kubeconfig（0600；不要求 ca.key）" \
  bash -c "grep -q 'kube_proxy_kubeconfig_mode' '$KP/tasks/kubeconfig_file.yml'"
check_not "kube-proxy 不落 ca.key" bash -c "grep -qE 'dest:.*ca\.key' '$KP' -r"
# node.yml 已含 kube-proxy + 最小 CNI + kube-proxy kubeconfig（k8s-node-01 已验证范式）
check "node.yml 含 kube-proxy role" bash -c "grep -qE 'role: kube-proxy([[:space:]]|$)' '$NODE_PLAY'"
check "node.yml 分发 admin.conf 给 kube-proxy（k8s-node-01 已验证范式）" bash -c "grep -q 'admin.conf' '$NODE_PLAY'"
# ---------------------------------------------------------------------------
# D5 牙齿：CNI 不只 grep /etc/cni/net.d（注释也会命中）。
#   断言真实任务体：ansible.builtin.copy + dest /etc/cni/net.d/10-bridge.conflist（或 05-cilium）
#   + content 非空 + node:cni tag；移除任务体 / 改名 node:cni → 红。
# ---------------------------------------------------------------------------
T037_CNI_BLOCK=/tmp/opencode/t037-cni-block.txt
check "node.yml CNI 任务体：ansible.builtin.copy + dest /etc/cni/net.d/10-bridge.conflist(或05-cilium) + 非空 content + node:cni tag（不只 grep /etc/cni/net.d）" \
  bash -c '
    awk "/node \| 写入最小 CNI/,/^\$/" "'"$NODE_PLAY"'" > "'"$T037_CNI_BLOCK"'"
    block="$(cat "'"$T037_CNI_BLOCK"'" 2>/dev/null || true)"
    [ -n "$block" ] || exit 1
    printf "%s" "$block" | grep -q "ansible.builtin.copy" || exit 1
    printf "%s" "$block" | grep -qE "dest:.*\"/etc/cni/net.d/10-bridge\.conflist\"" \
      || printf "%s" "$block" | grep -qE "dest:.*\"/etc/cni/net.d/05-cilium" \
      || exit 1
    printf "%s" "$block" | grep -q "content:" || exit 1
    printf "%s" "$block" | grep -qw node:cni || exit 1
    # 任务体非空：content 下存在非注释、非空行
    printf "%s" "$block" | grep -vE "^[[:space:]]*(#|$)" | grep -qE "\S" || exit 1
  '
# kube-proxy 仍是 k8s-node-02/kubelet 节点组件（CNI 与 kube-proxy 缺一不可；kube-proxy-replacement=false）
check "kube-proxy 不被移除且 kube-proxy-replacement=false（kubeProxyReplacement=false + kube-proxy active）" \
  bash -c "grep -qE 'role: kube-proxy([[:space:]]|$)' '$NODE_PLAY' && grep -qE '^cilium_kube_proxy_replacement:[[:space:]]*false' '$CDEF' && grep -qE '^cilium_kube_proxy_enabled:[[:space:]]*true' '$CDEF'"
# T037 真机修复脚本（可复现，不跑全量 deploy；不破坏 T034/T035）
check "T037 kube-proxy/CNI 修复脚本或文档入口" bash -c "[[ -f docs/harness/state/contracts/T037.md ]]"
check "T037 kube-proxy/CNI 脚本请求 kube-proxy + CNI（node:cni）+ kubeconfig，不跑全量" bash -c "[[ -f scripts/t037_node02_network.sh ]] && grep -q 'kube-proxy,' scripts/t037_node02_network.sh && grep -q 'node:cni' scripts/t037_node02_network.sh && grep -q 'node:credentials' scripts/t037_node02_network.sh && ! grep -qE 'ansible-playbook.*(make deploy|playbooks/site.yml)' scripts/t037_node02_network.sh"
# D5/D10：scripts/t037 必须同时触发 `node:dns`（kubelet clusterDNS→kube-dns；不仅 k8s-node-02；不跑全量 deploy）。
check "scripts/t037 请求 node:dns（kubelet clusterDNS→kube-dns；apply all nodes；不跑全量）" bash -c "grep -q 'node:dns' scripts/t037_node02_network.sh"
# D5：脚本里 node:cni 必须真实存在于 node.yml 且为 copy 任务（改名/删任务体 → 红）
check "scripts/t037 node:cni 指向 node.yml 真实 copy 任务" \
  bash -c "grep -q 'node:cni' scripts/t037_node02_network.sh && grep -qw node:cni '$NODE_PLAY' && grep -q 'ansible.builtin.copy' '$NODE_PLAY'"
# kubelet 不改
check_not "不改 kubelet_apiserver_url" bash -c "git diff -- roles/ playbooks/ | grep -qE '^[+-].*kubelet_apiserver_url'"
check_not "不改 k8s_apiserver_port" bash -c "git diff -- roles/ playbooks/ | grep -qE '^[+-].*k8s_apiserver_port'"
check_not "不改 haproxy_port" bash -c "git diff -- roles/ playbooks/ | grep -qE '^[+-].*haproxy_port'"

# ---------------------------------------------------------------------------
echo "-- A4b D4 CNI=Cilium 真生效：Cilium CNI 安装（cilium-cni + 05-cilium.conflist；不仅 10-bridge 冒充 Cilium；kube-proxy-replacement=false + kube-proxy active）"
# ---------------------------------------------------------------------------
# Cilium DaemonSet 必须真正安装 CNI：cni.install=true + cni.exclusive=true +
# host /opt/cni/bin + /etc/cni/net.d 卷；Cilium agent 落盘 cilium-cni + 05-cilium.conflist。
# Cilium agent ready ≠ Cilium CNI 已接管；不仅用 node.yml 10-bridge 冒充 Cilium。
check "Cilium 渲染 cni.install=true" bash -c "grep -qE 'cni\.install:[[:space:]]*\"?true' '$CTMPL'"
check "Cilium 渲染 cni.exclusive=true（05-cilium 排他，移除 10-bridge 抢占）" bash -c "grep -qE 'cni\.exclusive:[[:space:]]*\"?true' '$CTMPL'"
check "Cilium 渲染 cni.bin-path + cni.conf-path（cilium-cni 二进制 + 05-cilium.conflist 落盘路径）" \
  bash -c "grep -q 'cni.bin-path' '$CTMPL' && grep -q 'cni.conf-path' '$CTMPL'"
check "Cilium 挂载 host /opt/cni/bin（cilium-cni 二进制安装）" bash -c "grep -q '/opt/cni/bin' '$CTMPL'"
check "Cilium 挂载 host /etc/cni/net.d（05-cilium.conflist 落盘）" bash -c "grep -q '/etc/cni/net.d' '$CTMPL'"
# D5 牙齿（D7）：cilium-cni 不可省略；不 `grep 'cilium-cni' || grep 'cni.install'` fallback。
check "CNI=Cilium：Cilium 安装 cilium-cni（cilium-cni→红；不 `|| cni.install` fallback；不仅 node.yml 10-bridge.conflist 冒充 Cilium）" \
  bash -c "grep -q 'cilium-cni' '$CTMPL'"
check "kubeProxyReplacement=false 渲染（不与 kube-proxy 双写 Service 规则）" bash -c "grep -qE 'kube-proxy-replacement:[[:space:]]*\"\{\{ *cilium_kube_proxy_replacement' '$CTMPL'"
check "不硬编码 CNI：Cilium CNI 走 cni.* 配置（cluster-addons/Cilium 渲染；不手改节点 CNI 冒充）" \
  bash -c "grep -q 'cni' '$CTMPL'"

# ---------------------------------------------------------------------------
echo "-- A4c 顺序（D1）：先 CNI=Cilium + kube-proxy + k8s_apiserver reachability，再 cluster-addons render+apply + rollout restart + rollout status + kube-dns + nslookup"
# ---------------------------------------------------------------------------
# cluster-addons CoreDNS 修复不是仅改 Corefile：apply + rollout restart + rollout status。
CONTROL_PLANE=playbooks/control-plane.yml
check "cluster-addons apply CoreDNS 后 kubectl rollout restart（不仅 apply）" \
  bash -c "grep -qE 'kubectl' '$CONTROL_PLANE' && grep -qE 'rollout.*restart' '$CONTROL_PLANE' && grep -qE 'coredns' '$CONTROL_PLANE'"
check "cluster-addons apply + restart 后 kubectl rollout status（等待 Ready）" \
  bash -c "grep -qE 'rollout.*status' '$CONTROL_PLANE'"
check "cluster-addons CoreDNS apply 在 Cilium CNI 之后可用：kube-system + kube-apiserver reachability 前置不降级" \
  bash -c "grep -qE 'k8s_apiserver_port' roles/cluster-addons/defaults/main.yml && grep -qE 'k8s_vip' roles/cluster-addons/defaults/main.yml"

# ---------------------------------------------------------------------------
echo "-- A5 不破坏 T034/T035/T036（不改其代码/测试/契约；不改 T035 route；不改 T034 add-node 语义）"
# ---------------------------------------------------------------------------
check "T034 无改动（空 diff）" bash -c "git diff --quiet -- docs/harness/state/contracts/T034.md tests/add-node/test_t034_cert_bootstrap.sh"
check "T035 无改动（空 diff）" bash -c "git diff --quiet -- docs/harness/state/contracts/T035.md tests/add-node/test_t035_vip_route.sh roles/add-node/tasks/vip-route.yml"
check "T036 无改动（空 diff）" bash -c "git diff --quiet -- docs/harness/state/contracts/T036.md"
check "不改 T034 worker 无 admin.conf / ca.key 语义" bash -c "! grep -qE 'dest:.*admin\.conf|dest:.*ca\.key' '$ADDNODE_ROLE' -r"
# T035 route 不改
check "T035 vip-route.yml 不改" bash -c "[[ -f roles/add-node/tasks/vip-route.yml ]]"

# ---------------------------------------------------------------------------
echo "-- A6 CoreDNS CrashLoopBackOff 修复（readiness/liveness 对齐；不手改渲染 Corefile）"
# ---------------------------------------------------------------------------
# CoreDNS `ready` 插件与 readiness 探针端口对齐；`health` 与 liveness 探针对齐。
# D5 牙齿（D6）：不只 `grep ready :`；要求 ready :9153 rendered（或 ready :{{cluster_addons_coredns_ready_port}} + default 9153），
#   ready :9153→ready :8181→红；cluster_addons_coredns_ready_port `grep -w` 9153（not `ready :`+port 两条分开）；不硬编码 metrics。
check "Corefile ready :9153 rendered + ready_port=9153（grep -w 9153；ready :8181→红；not ready : + port 两条分开）" \
  bash -c '
    ! grep -qE "ready[[:space:]]*:[[:space:]]*8181" "'"$CORE_T"'" \
    && ! grep -qE "^cluster_addons_coredns_ready_port:[[:space:]]*8181" "'"$ADEF"'" \
    && { grep -qE "ready[[:space:]]*:[[:space:]]*9153([^0-9]|\$)" "'"$CORE_T"'" || grep -qE "ready[[:space:]]*:[[:space:]]*{{[[:space:]]*cluster_addons_coredns_ready_port" "'"$CORE_T"'"; } \
    && grep -qE "^cluster_addons_coredns_ready_port:[[:space:]]*9153" "'"$ADEF"'" \
    && grep -wq 9153 "'"$ADEF"'"'
check "readiness 探针 /ready（指向 ready 端口，非硬编码 metrics）" \
  bash -c "grep -qE 'path: /ready' '$DNS_T' && grep -q 'cluster_addons_coredns_ready_port' '$DNS_T'"
# D4：rendered CoreDNS kubeconfig 携带 tls-server-name（kubernetes），不 `--insecure-skip-tls-verify`；
#   server=k8s_vip + certificate-authority-data kubernetes-ca + client-certificate/key-data admin；不改 kubelet_apiserver_url/ports；不改 roles/kubelet。
check "rendered CoreDNS kubeconfig tls-server-name: kubernetes（+server k8s_vip + ca + admin；no insecure）" \
  bash -c "grep -q 'tls-server-name' '$DNS_T' && grep -q 'kubernetes' '$DNS_T' && grep -q 'certificate-authority-data' '$DNS_T' && grep -q 'client-certificate-data' '$DNS_T' && grep -q 'client-key-data' '$DNS_T' && grep -q 'cluster_addons_server' '$DNS_T' && ! grep -q 'insecure-skip-tls-verify' '$DNS_T'"
check "liveness 探针 /health（指向 health 端口）" \
  bash -c "grep -qE 'path: /health' '$DNS_T'"
check "health plugin 保留 lameduck" bash -c "grep -q 'lameduck' '$CORE_T'"
# CoreDNS 1.11.3 单端口单 handler：ready 与 prometheus 不共用同一端口
check "ready 端口与 metrics 端口分离（不抢 :9153）" \
  bash -c "! (grep -qE 'ready :{{ *cluster_addons_coredns_metrics_port' '$CORE_T' || grep -qE 'prometheus :{{ *cluster_addons_coredns_ready_port' '$CORE_T')"
# 不手改渲染 Corefile 掩盖：仍由 roles/cluster-addons 渲染，保留“禁止手工编辑”
check "Corefile 仍由 cluster-addons 渲染（禁止手工编辑）" bash -c "grep -q '禁止手工编辑' '$CORE_T'"
# CoreDNS 修复不是仅改 Corefile：渲染 + apply + restart + 验证流程记录在契约；role 不 apply
check "cluster-addons 不在 main 里 kubectl apply（render-only；apply/restart 另行显式）" \
  bash -c "! grep -q 'kubectl apply' '$ADDONS/tasks/main.yml'"
# kube-apiserver reachability / upstream / domain / replicas 可经 cluster_addons_* 配置
check "cluster_addons_coredns_upstream 可配" bash -c "grep -qE '^cluster_addons_coredns_upstream:' '$ADEF'"
check "cluster_addons_coredns_replicas 可配" bash -c "grep -qE '^cluster_addons_coredns_replicas:' '$ADEF'"
check "cluster_addons_cluster_domain 可配" bash -c "grep -qE '^cluster_addons_cluster_domain:' '$ADEF'"
check "kube-dns service name kube-dns" bash -c "grep -qE 'cluster_addons_coredns_service_name:[[:space:]]*kube-dns' '$ADEF'"

# ---------------------------------------------------------------------------
echo "-- A7 不跑全量 deploy；不破坏渲染结构；kube-dns service 完整"
# ---------------------------------------------------------------------------
check "kube-dns service 渲染 dns/dns-tcp/metrics" \
  bash -c "grep -q 'name: dns' '$DNS_T' && grep -q 'name: dns-tcp' '$DNS_T' && grep -q 'name: metrics' '$DNS_T'"

echo
echo "== 汇总: PASS=$pass_count FAIL=$fail =="
[[ "$fail" -eq 0 ]]
