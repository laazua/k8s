# admin.conf 迁移到独立管理节点

本文档说明如何将控制面节点上的 `/etc/kubernetes/admin.conf` 安全迁移到独立管理节点（不承担控制面/业务负载），用于日常 `kubectl` 运维。

## 适用场景与边界

- 适用：集群已部署完成，需要将管理员 kubeconfig 从 master 节点迁移到独立管理节点。
- 边界：不修改集群证书、不修改 Ansible 清单、不改变控制面 VIP；本操作仅复制/配置管理员凭据。
- 访问入口：本集群 `admin.conf` 使用控制面 VIP（示例 `https://192.168.165.70:6443`，以 `inventories/<env>/group_vars/all.yml` 的 `control_plane_vip` 为准）。VIP 不变时，无需重签 apiserver 证书或修改 SAN。

## 前置条件

- 管理节点（`ManagementNode.address`）可访问控制面 VIP:6443（`ManagementNode.network_access_vip=true`）。
- 管理节点已安装 `kubectl`，版本建议与集群一致（`ManagementNode.kubectl_version`）。
- 运维登录用户（`ManagementNode.user`）具备 SSH/SCP 能力；如需从 master 临时中转文件，需具备对应 sudo 权限。
- 源凭据存在于控制面节点（`AdminKubeconfig.source_path`，默认 `/etc/kubernetes/admin.conf`），且当前 kubeconfig 的 `server` 指向 VIP（`AdminKubeconfig.server`）。
- `admin.conf` 为高敏感凭据（`AdminKubeconfig.sensitivity=高敏感`）：禁止入库、禁止粘贴到工单/聊天、禁止写入 shell 历史中的明文内容。

## 迁移步骤

### 1. 备份管理节点旧配置

```bash
# 在独立管理节点执行（示例用户 zhangsan）
mkdir -p ~/.kube
if [ -f ~/.kube/config ]; then
  cp -a ~/.kube/config ~/.kube/config.bak.$(date +%Y%m%d%H%M%S)
fi
```

### 2. 从控制面节点安全复制 admin.conf

若 master 上 `admin.conf` 仅 root 可读，先在源端创建受控临时副本（限定属主与 600），复制后立即删除。

```bash
# 在独立管理节点执行（通过普通部署用户 SSH 到 master-1）
ssh zhangsan@<master-ip> "sudo install -m 600 -o zhangsan -g zhangsan /etc/kubernetes/admin.conf /tmp/admin.conf.kube-migrate"
scp zhangsan@<master-ip>:/tmp/admin.conf.kube-migrate ~/.kube/config
ssh zhangsan@<master-ip> "rm -f /tmp/admin.conf.kube-migrate"
```

设置目标权限（`AdminKubeconfig.permission_mode=600`）：

```bash
chmod 600 ~/.kube/config
```

> 说明：`/tmp/admin.conf.kube-migrate` 为临时副本（`AdminKubeconfig.temp_copy`），复制完成后必须清理；目标落盘路径为 `ManagementNode.kubeconfig_path`（默认 `~/.kube/config`）。

### 3. （可选）确认 kubeconfig 指向 VIP

```bash
kubectl --kubeconfig ~/.kube/config config view --minify -o jsonpath='{.clusters[0].cluster.server}{"\n"}'
```

预期：输出为 `https://<control_plane_vip>:6443`。

## 验证

先验网络连通性，再验集群权限：

```bash
# 1) VIP 连通性（VerificationResult.vip_healthz）
curl -sk https://<control_plane_vip>:6443/healthz

# 2) 集群查询（VerificationResult.kubectl_nodes）
kubectl --kubeconfig ~/.kube/config get nodes -o wide
```

预期：
- `healthz` 返回 `ok`
- `kubectl get nodes` 正常返回节点列表

## 常见故障排查

| 现象 | 可能原因（`VerificationResult.failure_type`） | 检查命令 | 处理 |
|------|-----------------------------------------------|----------|------|
| `curl` 超时/拒绝连接 | 网络/端口不通（网络） | `curl -sk https://<vip>:6443/healthz; nc -vz <vip> 6443` | 放行管理节点到 VIP:6443 的路由/防火墙 |
| `kubectl` 提示 permission denied / TLS/证书读取失败 | 文件权限或属主错误（权限） | `ls -l ~/.kube/config` | 确认属主为当前用户且权限为 `600` |
| `kubectl: command not found` 或版本异常 | 工具缺失/版本不匹配（工具） | `command -v kubectl; kubectl version --client` | 安装与集群一致版本的 `kubectl` |
| `kubectl` 能连但证书/地址异常 | 凭据内容错误或指向非 VIP（凭据） | `kubectl config view --minify` | 重新从源 master 复制 `admin.conf`，确认 `server` 为 VIP |

## 安全与处置

- **权限最小化**：`~/.kube/config` 仅当前运维用户可读写（600）；不要放到共享目录。
- **临时文件清理**：源端临时副本必须删除；核对 `MigrationRecord.temp_cleaned=true`。
- **禁止入库**：kubeconfig、证书私钥、token、密码不提交到 Git（仓库 `.gitignore` 已忽略 `kubeconfig*`/`*.key`/`.env` 等）。
- **旧配置备份**：覆盖前备份旧 `~/.kube/config`，便于回滚。
- **泄露/失控处置**：若凭据疑似泄露或管理节点失控，立即按组织流程吊销/轮换管理员凭据并审计影响范围；必要时重新签发管理访问凭据（本仓库不自动执行证书轮换）。
- **多管理节点分发**：每个节点单独复制、单独审计，避免共享传输渠道；记录 `MigrationRecord.source_node`/`MigrationRecord.target_node`/`MigrationRecord.operator`/`MigrationRecord.executed_at`/`MigrationRecord.verified`。

## 审计记录建议（最小字段）

- `MigrationRecord.operator`：执行人
- `MigrationRecord.source_node`：源控制面节点
- `MigrationRecord.target_node`：目标管理节点
- `MigrationRecord.executed_at`：执行时间
- `MigrationRecord.verified`：是否通过 healthz + `kubectl get nodes`
- `MigrationRecord.temp_cleaned`：临时副本是否清理

## 纳入 Ansible 控制端时的额外准备（可选）

若该独立管理节点还要执行本仓库 Ansible 运维（非仅 kubectl）：
- 准备本仓库代码与 `inventories/<env>/` 配置
- 准备 Ansible 运行环境（示例：`/home/zhangsan/ansible/bin/ansible-playbook`，`PYTHONPATH=/home/zhangsan/ansible`）
- 准备 SSH CA 用户证书/密钥（私钥不入库）
- kubeconfig 按本文档迁移并保护权限

不需要修改 `control_plane_vip`、keepalived/haproxy 配置，也不需要改 `hosts.ini`（除非要把该节点纳入 Ansible 管控清单）。
