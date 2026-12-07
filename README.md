# k8s

---

## 部署快速开始

完整手册见 [`docs/usage.md`](docs/usage.md)，全部可配置项见自动生成的
[`docs/variables.md`](docs/variables.md)。

```bash
# 1) 初始化 inventory（按真实拓扑填写 [k8s_master]/[etcd]/[k8s_node]）
cp inventory/hosts.example inventory/hosts.ini

# 2) 一条命令部署（控制面 + 工作节点，幂等可重复执行）
make deploy INVENTORY=inventory/hosts.ini

# 3) 验证
kubectl get nodes -o wide
```

> SSH CA 免密登录是**独立于 `site.yml` 的部署前置**：先用已有的 root/管理员 SSH + `become`
> 执行 `ansible-playbook -i inventory/hosts.ini playbooks/ssh-ca.yml`（配置节点信任与 sudo），
> 再用普通用户 `ansible_user` + `become` 执行 `make deploy` / `playbooks/site.yml`。
> `make deploy` 本身不编排 ssh-ca、也不要求 `ssh_ca_pubkey` 变量；详见
> [`docs/usage.md`](docs/usage.md#ssh-ca-免密登录与免密提权)。

常用后续操作：

```bash
# 加节点：只对新节点执行（不重建 CA、不影响既有节点）
ansible-playbook -i inventory/hosts.ini playbooks/add-node.yml -l <new-node>

# 升级 / 回滚（相邻 minor，升级前自动备份 etcd 与证书）
ansible-playbook -i inventory/hosts.ini playbooks/upgrade.yml -e upgrade_version=1.32.13 --limit k8s_master

# 一键端到端验收（沙箱真实执行，约 30 分钟）
make test-e2e-full
```

> 无镜像/离线/多节点等**已知限制**见 [`docs/usage.md`](docs/usage.md#已知限制)。

---

## 高可用架构设计

```
默认 hybrid：master 兼作 Node（带 control-plane:NoSchedule 污点，业务不落 master）
┌────────────────────── 控制面 (k8s_master) ──────────────────┐
│ etcd ×3 (HA) + keepalived (VRRP VIP) + haproxy (LB)          │
│ apiserver / controller-manager / scheduler                   │
│ containerd / kubelet / kube-proxy（hybrid 默认；cpo 可选关闭） │
└───────────────────────────────────────────────────────────┘
                               │ 业务 Pod（无 toleration）仅调度至
┌────────────────────── 数据面 (k8s_node) ──────────────────┐
│ containerd / kubelet / kube-proxy / cilium (CNI)             │
└───────────────────────────────────────────────────────────┘
```

- **HA 组件**：etcd（奇数成员 HA）+ keepalived（VRRP VIP）+ haproxy（负载均衡 VIP:6443 → apiserver）+ apiserver/controller-manager/scheduler。
- **集群入口**：`make deploy INVENTORY=inventory/hosts.ini` → `playbooks/site.yml` → control-plane（tags `control-plane`）+ node（tags `node`）→ post_tasks 用 `kubectl apply` 下发 RBAC + CoreDNS（`run_once: true`）。

### k8s_master 是否应安装 k8s_node 组件

**默认 `k8s_topology: hybrid`（v1.21）：master 兼作 Node。** `control-plane` play 显式装配 `containerd`/`kubelet`/`kube-proxy`，kubelet 凭据由 PKI 权威机按 node 同一流程签发/分发，master 注册为 Node 且 `Ready`，带 `node-role.kubernetes.io/control-plane:NoSchedule` 污点与角色标签。业务隔离靠 **NoSchedule 污点**（CNI/CoreDNS 已容忍控制面污点），不带 toleration 的 Pod 不会落 master。

**`control-plane-only` 可选模式：master 非 Node。** 不装/不启 `kubelet`/`kube-proxy`/`containerd`，历史残留幂等 stop/disable；`kubectl get nodes` 不含 master。切换回 hybrid 前需注意：control-plane-only 切换后遗留的旧 master Node 对象不会被自动破坏性删除（已知遗留，见 `docs/usage.md`）。

---

## 查看集群状态

在任一 master 上执行（本项目把 `kubectl` 装在 `/usr/local/bin/kubectl`，kubeconfig 为 `/etc/kubernetes/admin.conf`）：

```bash
export KUBECONFIG=/etc/kubernetes/admin.conf

# 1) 集群层：节点 / 全部 Pod / 控制面工作负载 / API 健康
kubectl get nodes -o wide            # 默认 hybrid：三 master 也会作为 Node 出现（带 control-plane:NoSchedule 污点/角色标签）；业务 Pod 仍只落 [k8s_node]
kubectl get pods -A
kubectl -n kube-system get deploy,svc
kubectl get --raw /healthz           # 期望输出 ok
```

```bash
# 2) 项目自带冒烟（见 docs/usage.md 的「验证」章节）
KUBECONFIG=/etc/kubernetes/admin.conf make smoke-e2e
```

```bash
# 3) 组件层：控制面服务 + etcd 三成员健康
systemctl status etcd kube-apiserver kube-controller-manager kube-scheduler keepalived haproxy
# 默认 hybrid：master 也是 Node，kubelet/containerd 应为 active；control-plane-only 模式下应为 inactive
systemctl is-active kubelet containerd
ETCDCTL_API=3 /usr/local/bin/etcdctl \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key \
  --endpoints=https://127.0.0.1:2379 endpoint health --cluster
```

排查异常 Pod（如 CoreDNS）：

```bash
kubectl -n kube-system describe pod -l k8s-app=kube-dns
kubectl -n kube-system logs -l k8s-app=kube-dns --previous
```

---

## [项目初始化(参考这里)](docs/init.md)

---

## [harness 使用说明(参考这里)](docs/harness-usage.md)

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。


