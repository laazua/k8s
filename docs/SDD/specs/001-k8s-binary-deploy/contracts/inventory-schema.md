# 契约：Inventory 与变量

## Inventory 分组

```ini
[masters]
master-1 ansible_host=10.0.0.11
master-2 ansible_host=10.0.0.12
master-3 ansible_host=10.0.0.13

[nodes]
node-1 ansible_host=10.0.0.21

[k8s_cluster:children]
masters
nodes
```

## 必填变量（group_vars/all.yml）

| 变量 | 类型 | 示例/说明 | 约束 |
|------|------|-----------|------|
| `kubernetes_version` | string | `1.30.2` | 支持矩阵内 |
| `etcd_version` | string | `3.5.13` | 与 K8s 兼容 |
| `containerd_version` | string | `1.7.16` | 支持矩阵内 |
| `cilium_version` | string | `1.15.5` | 支持矩阵内 |
| `control_plane_vip` | string | `10.0.0.10` | VIP 可用 |
| `control_plane_port` | int | `6443` | 端口可用 |
| `pod_cidr` | string | `10.244.0.0/16` | 合法 CIDR |
| `service_cidr` | string | `10.96.0.0/12` | 合法 CIDR |
| `artifact_download_proxy` | map | http/https/no_proxy | 可为空 |
| `binary_checksums` | map | 组件->sha256 | 必填 |

## 可选变量

| 变量 | 默认 | 说明 |
|------|------|------|
| `image_registry_mirror` | 空 | 镜像加速/代理（如需） |
| `ntp_servers` | 系统默认 | 时间同步 |
| `kubelet_extra_args` | `{}` | 节点附加参数 |
| `cilium_values` | `{}` | Cilium 配置覆盖 |

## 安全变量（不得入库明文）

- SSH CA 私钥或签发凭据
- Ansible Vault 密码
- 私有仓库凭据（如有）

这些值通过外部变量文件、环境注入或 Ansible Vault 提供。
