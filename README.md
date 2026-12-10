# k8s

Ansible 二进制方式部署高可用 Kubernetes 集群（containerd + Cilium，VIP/HA，支持加节点/升级/证书续签）。

## 快速开始

```bash
# 1) 准备 inventory
cp inventory/hosts.example inventory/hosts.ini

# 2) 首次引导：SSH CA + 普通用户 sudo（节点未初始化时用 root 交互输入密码，不入库）
make ssh-ca INVENTORY=inventory/hosts.ini BOOTSTRAP=root
# 只引导单台(inventory/hosts.ini中配置好)：
make ssh-ca INVENTORY=inventory/hosts.ini BOOTSTRAP=root LIMIT=k8s-node-02

# 3) 部署集群
make deploy INVENTORY=inventory/hosts.ini

# 4) 验证
kubectl --kubeconfig /etc/kubernetes/admin.conf get nodes -o wide
```

## Makefile 常用命令

```bash
make help                                                    # 查看全部目标

# SSH CA（部署前置）
make ssh-ca INVENTORY=inventory/hosts.ini BOOTSTRAP=root     # 首次引导（root + --ask-pass 交互）
make ssh-ca INVENTORY=inventory/hosts.ini                    # 已有免密 sudo 后刷新 CA 信任
make ssh-cert-renew CA_KEY=./ssh_user_ca PUBKEY=~/.ssh/id_ed25519.pub PRINCIPALS=zhangsan

# 集群
make deploy INVENTORY=inventory/hosts.ini                    # 部署/收敛
make reset  INVENTORY=inventory/hosts.ini RESET_CONFIRM=yes  # 破坏性清理（保留 SSH/sudo/CA）

# 节点（配置~/.kube/config和sudo ip route replace <k8s_vip>/32 dev <k8s_vip_interface>）
# 控制端(当前项目所在主机)期望 /etc/kubernetes/admin.conf、/usr/local/bin/kubectl
make add-node INVENTORY=inventory/hosts.ini NODE=k8s-node-02 # 新增 worker（自动处理节点侧 admin.conf/VIP 路由）

# 升级 / 回滚（先控面后节点；rollback 需指定备份目录）
make upgrade  INVENTORY=inventory/hosts.ini UPGRADE_VERSION=1.32.13 LIMIT=k8s_master
kubectl get --raw /version   # 确认控制面已到目标版本
make upgrade  INVENTORY=inventory/hosts.ini UPGRADE_VERSION=1.32.13 LIMIT=k8s_node
kubectl get nodes -o wide    # 确认节点 VERSION 均为目标版本
make rollback INVENTORY=inventory/hosts.ini ROLLBACK_DIR=/var/backups/kubernetes/upgrade/<ts> [LIMIT=k8s_master|k8s_node]
# 可选 drain（业务节点维护窗口）：EXTRA='-e upgrade_drain_cordon_enabled=true'

# 证书
make pki-check                                               # 检查 K8s 证书到期
make pki-renew INVENTORY=inventory/hosts.ini                 # 续签（site.yml --tags pki）
```

> 说明：`add-node` 的节点侧 `admin.conf`/VIP 路由由 playbook 自动处理；`ip route replace ...` + `admin.conf` 拷贝仅用于“长期外部主机 kubectl 访问 VIP”场景（手工），不是新增 worker 前提。

## 文档

- 运维手册（详细步骤/排障/升级/证书/外部 kubectl）：[`docs/usage.md`](docs/usage.md)
- 变量清单：[`docs/variables.md`](docs/variables.md)
- Harness：[`docs/harness-usage.md`](docs/harness-usage.md)

## License

[MIT](LICENSE)
