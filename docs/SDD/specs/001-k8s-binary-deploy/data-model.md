# 数据模型：Kubernetes 二进制部署自动化平台

**日期**：2026-12-30  
**来源**：`spec.md`、`research.md`

> 本模型描述项目配置与运维对象的数据结构（非数据库表）。字段名为规划契约，实施时以 Ansible 变量/清单结构落地。

## 实体 1：ClusterConfig（集群配置）

| 字段 | 类型 | 必填 | 说明 | 校验规则 |
|------|------|------|------|----------|
| `cluster_name` | string | 是 | 集群标识 | 非空；DNS label 友好 |
| `kubernetes_version` | string | 是 | 目标 Kubernetes 版本 | 语义化版本，如 `1.30.2`；必须在支持矩阵内 |
| `etcd_version` | string | 是 | etcd 版本 | 与 Kubernetes 版本兼容矩阵匹配 |
| `containerd_version` | string | 是 | containerd 版本 | 与支持矩阵匹配 |
| `cilium_version` | string | 是 | Cilium 版本 | 与支持矩阵匹配 |
| `pod_cidr` | cidr | 是 | Pod 网段 | 合法 CIDR；不与 node/service 冲突 |
| `service_cidr` | cidr | 是 | Service 网段 | 合法 CIDR；不与 node/pod 冲突 |
| `control_plane_endpoint` | object | 是 | 控制面入口 | 见下 |
| `proxy` | object | 否 | 下载代理配置 | 见下 |
| `artifact_base_url` | string/url map | 否 | 制品下载基址/映射 | URL 合法；可按组件覆盖 |
| `artifact_checksums` | map | 是 | 制品 sha256 校验值 | 每个启用制品必须有 sha256 |
| `os_support_matrix` | list | 是 | 声明兼容的发行版 | 至少覆盖 RHEL 系列与 Debian/Ubuntu 系列各 1 种 |
| `taint_control_plane` | bool | 是 | 控制面是否禁止业务调度 | 默认 `true`（满足 FR-008） |

### `control_plane_endpoint`
| 字段 | 类型 | 必填 | 校验 |
|------|------|------|------|
| `vip` | ip | 是 | 可达且不冲突 |
| `port` | int | 是 | 默认 6443；1-65535 |
| `dns_name` | string | 否 | 合法 DNS 名称 |

### `proxy`
| 字段 | 类型 | 必填 | 校验 |
|------|------|------|------|
| `http_proxy` | url | 否 | 空或合法 URL |
| `https_proxy` | url | 否 | 空或合法 URL |
| `no_proxy` | string | 否 | 逗号分隔主机/网段列表 |

## 实体 2：NodeInventory（节点清单）

| 字段 | 类型 | 必填 | 说明 | 校验规则 |
|------|------|------|------|----------|
| `hostname` | string | 是 | 主机名 | 唯一；符合主机名规范 |
| `ansible_host` | ip/hostname | 是 | 连接地址 | 可达 |
| `role` | enum | 是 | 节点角色 | `master` 或 `node` |
| `ssh_user` | string | 是 | SSH 用户 | 有 sudo 权限 |
| `ssh_port` | int | 否 | SSH 端口 | 默认 22 |
| `labels` | map | 否 | 节点标签 | key/value 合法 |
| `taints` | list | 否 | 额外污点 | master 默认包含 control-plane 不可调度约束 |

**关系**：
- 一个 `ClusterConfig` 关联多个 `NodeInventory`。
- `role=master` 节点集合必须满足 HA 基线（首版验收：3 个）。

## 实体 3：ControlPlaneEndpoint（控制面入口）

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| `vip` | ip | 是 | keepalived 管理的虚拟 IP |
| `port` | int | 是 | haproxy 监听端口 |
| `backend_members` | list<NodeInventory> | 是 | master 节点 apiserver 后端 |
| `health_check_path` | string | 是 | apiserver 健康检查路径（如 `/healthz`） |

**状态**：
- `UNCONFIGURED` → `CONFIGURING` → `ACTIVE` → `DEGRADED`（部分后端不可用）→ `ACTIVE`
- 任一状态下不得出现“无健康后端但仍宣告成功”的终态。

## 实体 4：CertificateAsset（证书与凭据资产）

| 字段 | 类型 | 必填 | 说明 | 校验规则 |
|------|------|------|------|----------|
| `name` | string | 是 | 证书/凭据标识 | 唯一 |
| `type` | enum | 是 | 类型 | `k8s-ca`/`k8s-component`/`etcd`/`kubeconfig`/`ssh-user-cert` |
| `scope` | enum | 是 | 范围 | `cluster`/`node`/`user` |
| `path` | path | 是 | 存放路径 | 位于受控目录；私钥权限受限 |
| `not_after` | datetime | 是 | 到期时间 | 续签后必须晚于续签前 |
| `owner` | string | 是 | 关联组件/用户 | 如 apiserver、etcd、ansible-admin |
| `renewable` | bool | 是 | 是否支持续签 | 关键证书必须为 `true` |

**覆盖范围（FR-012/FR-013）**：
- Kubernetes 关键证书：CA（按策略）、apiserver、apiserver-kubelet-client、front-proxy（如启用）、controller-manager、scheduler、etcd（server/peer/healthcheck）、kubelet 客户端/服务端相关证书、admin/controller-manager/scheduler/kubelet kubeconfig 中的客户端证书。
- SSH：运维/Ansible 访问节点用 SSH 用户证书（由 SSH CA 签发）。

**状态转换**：
- `MISSING` → `ISSUED` → `VALID` → `EXPIRING` → `RENEWING` → `VALID`
- `RENEWING` → `FAILED`（保留旧证书可用时不得覆盖为不可用状态；必须记录失败原因）

## 实体 5：OperationRun（运维任务执行记录）

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|----------|
| `run_id` | string | 是 | 执行标识（时间/UUID） |
| `action` | enum | 是 | `deploy`/`scale`/`upgrade`/`renew-k8s-certs`/`renew-ssh-ca`/`preflight` |
| `target_version` | string | 条件必填 | upgrade/deploy 时必填 |
| `source_version` | string | 条件必填 | upgrade 时必填 |
| `operator` | string | 是 | 执行人/自动化身份 |
| `started_at` | datetime | 是 | 开始时间 |
| `ended_at` | datetime | 否 | 结束时间 |
| `result` | enum | 是 | `SUCCESS`/`FAILED`/`BLOCKED` |
| `failed_step` | string | 否 | 失败步骤/role/task |
| `summary` | string | 是 | 人类可读摘要 |

**校验规则**：
- `upgrade` 时 `target_version` 只能是同 patch 或高一个 minor。
- `result=FAILED/BLOCKED` 时必须有 `failed_step` 或明确阻断原因。

## 实体关系

```text
ClusterConfig 1 --- N NodeInventory
ClusterConfig 1 --- 1 ControlPlaneEndpoint
ClusterConfig 1 --- N CertificateAsset
ClusterConfig 1 --- N OperationRun
NodeInventory N --- 1 ControlPlaneEndpoint (master 作为 backend)
CertificateAsset N --- 1 NodeInventory (节点范围证书)
```

## 全局校验规则（映射需求）

- **VR-001（FR-003/SC-002）**：部署目标 OS 必须命中声明兼容矩阵，否则 preflight 标记为不支持（可显式 override 但不计入首版验收）。
- **VR-002（FR-007/SC-003）**：master 数量 < 3 时禁止按 HA 验收目标宣告成功。
- **VR-003（FR-008/SC-004）**：master 必须带 control-plane 不可调度污点/约束。
- **VR-004（FR-011）**：升级路径不允许跨多个 minor。
- **VR-005（FR-009）**：启用代理时下载任务必须继承代理变量；no_proxy 必须包含集群内网关键地址。
- **VR-006（FR-017）**：私钥/令牌文件不得写入仓库跟踪路径；示例配置仅占位。
