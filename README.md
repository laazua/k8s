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
┌────────────────────── 控制面 (k8s_master) ──────────────────┐
│ etcd ×3 (HA, 奇数成员) + keepalived (VRRP VIP)                │
│     + haproxy (LB: VIP:6443 → apiserver)                     │
│ apiserver(+HA) / controller-manager / scheduler             │
└───────────────────────────────────────────────────────────┘
                               │ 仅调度业务工作负载至
┌────────────────────── 数据面 (k8s_node) ──────────────────┐
│ kubelet / kube-proxy / cilium (CNI)                         │
└───────────────────────────────────────────────────────────┘
```

- **HA 组件**：etcd（奇数成员 HA）+ keepalived（VRRP VIP）+ haproxy（负载均衡 VIP:6443 → apiserver）+ apiserver/controller-manager/scheduler。
- **集群入口**：`make deploy INVENTORY=inventory/hosts.ini` → `playbooks/site.yml` → control-plane（tags `control-plane`）+ node（tags `node`）→ post_tasks 用 `kubectl apply` 下发 RBAC + CoreDNS（`run_once: true`）。

### k8s_master 是否应安装 k8s_node 组件

**设计结论：不必要，也不应安装。** master 只跑控制面组件（apiserver/controller-manager/scheduler/etcd/keepalived/haproxy 等），kubelet/kube-proxy（即 `k8s_node` 组件）只属于 worker 节点；`control-plane` play 内含 `kubelet` 角色与设计原则「业务只调度至 node」相悖，属需清理项（已随 T022 收口转入后续任务链）。

---

## [项目初始化(参考这里)](docs/init.md)

---

## [harness 使用说明(参考这里)](docs/harness-usage.md)

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。


