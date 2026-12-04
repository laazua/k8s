#!/usr/bin/env bash
# =============================================================================
# T037 k8s-node-02 节点网络最小复验（**不**跑全量 make deploy；**不**破坏 T034/T035/T036）
#
# 目标：kube-proxy active + kubelet/containerd active + /etc/cni/net.d 非空 +
#       k8s-node-02 Ready=True（由 kubelet 自清 not-ready taint）。
#
# 复用已验证 `playbooks/node.yml`（k8s-node-01 范式），仅对目标节点、仅 kube-proxy +
# kubeconfig + 最小 CNI + kube-proxy 前置（不跑全量 node play / 不跑 control-plane）。
# kube-proxy kubeconfig 与 node.yml 一致（source=admin.conf；**不要求 worker 落 ca.key**；
# admin.conf 不由 add-node/T034 产出，此处为 kube-proxy 单独目标运行时显式分发）。
#
# 不改 kubelet_apiserver_url / k8s_apiserver_port / haproxy_port（T034/T035/T036 口径不变）；
# **不改 T035 `roles/add-node/tasks/vip-route.yml`**；不跑 `make deploy`；不 `kubectl replace --force`。
#
# 用法:
#   INVENTORY=inventory/hosts.ini NODE=k8s-node-02 scripts/t037_node02_network.sh
#   然后（kube-proxy + CNI 就绪后）应用 Cilium（可选完整 apply，T037 roles/cilium）:
#   ansible-playbook -i "$INVENTORY" playbooks/node.yml -l "$NODE" \
#     --tags cilium -e cilium_apply=true
# =============================================================================
set -euo pipefail

cd "$(dirname "$0")/.." || exit 2

INVENTORY="${INVENTORY:-inventory/hosts.ini}"
NODE="${NODE:-k8s-node-02}"
ANSIBLE_PLAYBOOK="${ANSIBLE_PLAYBOOK:-$(command -v ansible-playbook 2>/dev/null || echo "$HOME/ansible/bin/ansible-playbook")}"

if [[ -x "$ANSIBLE_PLAYBOOK" ]]; then
  :
else
  echo "ansible-playbook 未找到：$ANSIBLE_PLAYBOOK" >&2
  exit 2
fi

echo "== T037 目标节点网络最小修复：$NODE（不跑全量 deploy）=="

# kube-proxy（+ kubeconfig）+ 最小 CNI + kube-proxy 前置；不动 kubelet/containerd/ T034/T035。
"$ANSIBLE_PLAYBOOK" -i "$INVENTORY" playbooks/node.yml -l "$NODE" \
  --tags kube-proxy,node:credentials,node:cni,node:prereq,node:dns

echo "== 只读复核 =="
if command -v kubectl >/dev/null 2>&1; then
  kubectl get node "$NODE" -o wide || true
  kubectl get node "$NODE" -o jsonpath='{.status.conditions}' | grep -o '"type":"Ready"[^}]*' || true
  kubectl get node "$NODE" -o jsonpath='{.spec.taints}' || true
fi
