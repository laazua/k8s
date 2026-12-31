# k8s 二进制部署 Ansible 项目

本项目用于以**二进制方式**部署和运维 Kubernetes 集群（Ansible 自动化），支持通用 Linux `systemd` 环境、可配置版本/代理/制品校验、控制面高可用（`keepalived` + `haproxy` VIP）、`containerd` + `Cilium`，以及节点扩容、Kubernetes 证书续签、SSH CA 用户证书续签。

**执行边界**：root 仅用于一次性引导；引导完成后切换到普通部署用户（默认 `zhangsan`，由 `deploy_user.name` 配置，`ansible_become: true`）进行日常部署/运维。敏感信息（root 密码、SSH CA 私钥、kubeconfig、token、证书私钥）不得写入仓库。

## 导航

- [项目说明](#项目说明)
- [部署集群（前置操作：SSH CA 信任）](#部署集群前置操作ssh-ca-信任)
- [续签 SSH CA](#续签-ssh-ca)
- [加入新节点](#加入新节点)
- [Kubernetes 集群节点证书续签](#kubernetes-集群节点证书续签)

## 项目说明

### 适用场景与能力边界

- 适用：需要在通用 Linux 主机上以二进制方式交付 Kubernetes 集群，并通过 Ansible 做可重复部署/运维。
- 集群基线：控制面 HA（VIP + API Server 负载均衡）、业务负载默认调度到 worker 节点。
- 运维入口：`Makefile` 与 `playbooks/*.yml`（部署 `playbooks/site.yml`、扩容 `playbooks/scale.yml`、升级 `playbooks/upgrade.yml`、K8s 证书续签 `playbooks/renew-k8s-certs.yml`、SSH CA 续签 `playbooks/renew-ssh-ca.yml`）。
- 详细参数与矩阵见：[`docs/operations.md`](docs/operations.md)、[`docs/support-matrix.md`](docs/support-matrix.md)、[`docs/verification-evidence.md`](docs/verification-evidence.md)、[`docs/deployment-2026-12-30.md`](docs/deployment-2026-12-30.md)。

### 最少配置清单（2 个文件）

- 配置入口仅 2 个文件（不建议修改 `roles/*/defaults/main.yml`）：
  - `inventories/<env>/hosts.ini`：主机 IP、分组、`ansible_user="{{ deploy_user.name }}"`
  - `inventories/<env>/group_vars/all.yml`：VIP/版本/`deploy_user`/SSH CA/制品校验等
- 控制端：可执行 `ansible-playbook`（本环境示例：`/home/zhangsan/ansible/bin/ansible-playbook`，需设置 `PYTHONPATH=/home/zhangsan/ansible`）。
- 敏感材料由运维环境提供：root 密码仅用于引导阶段；SSH CA 私钥不入库；不要提交 `.env`、`*.key`、`*.pem`、kubeconfig。

## 部署集群（前置操作：SSH CA 信任）

### 前置条件

- 已准备 inventory：`inventories/<env>/hosts.ini` 与 `inventories/<env>/group_vars/all.yml`。
- 目标主机可通过 root（或等效特权通道）完成一次性引导。
- 控制端已准备 SSH CA 公私钥（私钥不入库），并在 `group_vars/all.yml` 配置 `ssh_ca.ca_pub_path` / `ssh_ca.key_path`。
- 控制端当前用户已有待签发公钥（默认 `~/.ssh/id_ed25519.pub`）。

### 执行步骤

1. **前置（SSH CA 信任/引导）**：root 一次性创建部署用户、配置免密 sudo、安装 `TrustedUserCAKeys`（`playbooks/bootstrap.yml`）。

```bash
cd /opt/codes/k8s
export PYTHONPATH=/home/zhangsan/ansible
make bootstrap INVENTORY=inventories/<env>/hosts.ini EXTRA_ARGS='-u root -k'
# 等价：ansible-playbook -i inventories/<env>/hosts.ini playbooks/bootstrap.yml -u root -k
```

2. **前置（签发 SSH 用户证书）**：在控制端为部署用户签发证书（不入库私钥）。

```bash
make renew-ssh-ca INVENTORY=inventories/<env>/hosts.ini SSH_CA_KEY_PATH=~/.ssh/k8s-ssh-ca
# 等价：ansible-playbook -i inventories/<env>/hosts.ini playbooks/renew-ssh-ca.yml -e ssh_ca_key_path=~/.ssh/k8s-ssh-ca
```

3. **执行部署（普通部署用户）**：

```bash
make deploy INVENTORY=inventories/<env>/hosts.ini
# 等价：ansible-playbook -i inventories/<env>/hosts.ini playbooks/site.yml
```

### 验证

```bash
ssh -o BatchMode=yes <deploy_user>@<master-ip> 'id -un; sudo -n true && echo SUDO_OK'
ssh -o BatchMode=yes <deploy_user>@<master-ip> \
  'sudo env KUBECONFIG=/etc/kubernetes/admin.conf /usr/local/bin/kubectl get nodes -o wide'
curl -sk https://<control_plane_vip>:6443/healthz
```

预期：部署用户可免密登录且 `sudo -n` 成功；节点 `Ready`；VIP `/healthz` 返回 `ok`。

### 注意事项

- `bootstrap` 仅用于首次/修复信任；后续部署、升级、扩容、续签都使用普通部署用户（引导后切换到普通部署用户执行）。
- 若目标机外网不稳定，可提前将制品放入 `/opt/k8s-artifacts`，`artifact_checksum_mode: auto` 会复用缓存并生成 manifest。

## 续签 SSH CA

### 前置条件

- 控制端可访问 `ssh_ca.key_path` 指定的 CA 私钥（仅本地安全存放，不入库）。
- `inventories/<env>/group_vars/all.yml` 中 `deploy_user.name`、`ssh_ca.*` 配置正确。
- 目标主机已完成 SSH CA 信任（已执行过 `bootstrap`）。

### 执行步骤

```bash
cd /opt/codes/k8s
export PYTHONPATH=/home/zhangsan/ansible
make renew-ssh-ca INVENTORY=inventories/<env>/hosts.ini SSH_CA_KEY_PATH=~/.ssh/k8s-ssh-ca
# 等价：ansible-playbook -i inventories/<env>/hosts.ini playbooks/renew-ssh-ca.yml -e ssh_ca_key_path=~/.ssh/k8s-ssh-ca
```

### 验证

```bash
ssh-keygen -L -f ~/.ssh/id_ed25519-cert.pub | sed -n '1,20p'
ssh -o BatchMode=yes <deploy_user>@<node-ip> 'echo SSH_OK'
```

预期：证书主体/有效期更新；目标节点可免密登录。

### 注意事项

- 本操作续签的是**SSH 用户证书**（运维访问）；CA 私钥不入库、不写入 README/清单。
- 若证书仍被拒绝，优先检查目标机 `TrustedUserCAKeys` 与控制端证书是否匹配。

## 加入新节点

### 前置条件

- 已在 `inventories/<env>/hosts.ini` 的 `[nodes]` 组新增节点（例如 `node-2`），并确认 `ansible_user="{{ deploy_user.name }}"`。
- 新节点已完成 SSH CA 信任前置（同部署前置）：可先对新节点执行 `bootstrap`，再执行 `renew-ssh-ca`。
- 控制端到新节点可用普通部署用户免密 SSH，且该用户可 `sudo -n`。

### 执行步骤

1. **修改清单**：新增节点后再执行命令（避免误操作已有节点）。
2. **前置（SSH CA 信任/引导）**：

```bash
make bootstrap INVENTORY=inventories/<env>/hosts.ini EXTRA_ARGS='--limit node-2 -u root -k'
make renew-ssh-ca INVENTORY=inventories/<env>/hosts.ini SSH_CA_KEY_PATH=~/.ssh/k8s-ssh-ca
```

3. **执行扩容（普通部署用户）**：

```bash
make scale INVENTORY=inventories/<env>/hosts.ini LIMIT=node-2
# 等价：ansible-playbook -i inventories/<env>/hosts.ini playbooks/scale.yml --limit "masters[0]:node-2"
```

### 验证

```bash
ssh -o BatchMode=yes <deploy_user>@<master-ip> \
  'sudo env KUBECONFIG=/etc/kubernetes/admin.conf /usr/local/bin/kubectl get nodes -o wide'
```

预期：新节点 `Ready`；Cilium Agent 在新节点运行；master 保持 `control-plane:NoSchedule`。

### 注意事项

- 新节点必须先具备 SSH CA 信任与部署用户 sudo，再执行 `scale`。
- 节点加入失败时，先确认 `/opt/k8s-artifacts` 制品、containerd/kubelet 日志与控制面证书分发是否正常（详见 `docs/operations.md`）。

## Kubernetes 集群节点证书续签

### 前置条件

- 集群当前可访问（`kubectl` 可连接 API Server）。
- 以普通部署用户执行，且目标主机具备免密 sudo。
- 建议在维护窗口执行，并提前确认控制面健康。

### 执行步骤

```bash
cd /opt/codes/k8s
export PYTHONPATH=/home/zhangsan/ansible
make renew-k8s-certs INVENTORY=inventories/<env>/hosts.ini
# 等价：ansible-playbook -i inventories/<env>/hosts.ini playbooks/renew-k8s-certs.yml
```

### 验证

```bash
ssh -o BatchMode=yes <deploy_user>@<master-ip> \
  'sudo env KUBECONFIG=/etc/kubernetes/admin.conf /usr/local/bin/kubectl get nodes'
ssh -o BatchMode=yes <deploy_user>@<master-ip> \
  'sudo kubeadm certs check-expiration 2>/dev/null || sudo openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -enddate'
```

预期：控制面组件正常、节点仍为 `Ready`；证书到期时间已刷新（以实际环境检查命令为准）。

### 注意事项

- 本操作面向 Kubernetes 集群证书（非 SSH CA 用户证书）；SSH 运维证书续签请使用上文“续签 SSH CA”。
- 若环境未安装 `kubeadm`，使用 `openssl`/组件健康检查做替代验证。

> 更多细节与排障：[`docs/adminconf-migration.md`](docs/adminconf-migration.md) · [`docs/operations.md`](docs/operations.md) · [`docs/deployment-runbook-20261230.md`](docs/deployment-runbook-20261230.md) · [`docs/deployment-2026-12-30.md`](docs/deployment-2026-12-30.md)
