# 数据模型：配置项收敛

## 实体 1：ConfigEntryPoint（配置入口）

| 字段 | 类型 | 必填 | 说明 | 校验 |
|------|------|------|------|------|
| `hosts_file` | path | 是 | 主机与连接入口 | 固定为 `inventories/<env>/hosts.ini` |
| `vars_file` | path | 是 | 集中变量入口 | 固定为 `inventories/<env>/group_vars/all.yml` |

## 实体 2：RequiredConfig（必填配置）

| 字段 | 类型 | 必填 | 说明 | 校验 |
|------|------|------|------|------|
| `inventory_hosts` | list | 是 | master/node 主机列表 | master>=3，node>=1（按现有基线） |
| `control_plane_vip` | string | 是 | 控制面 VIP | 非空、非示例占位 |
| `kubernetes_version` | string | 是 | K8s 版本 | 非空 |
| `artifact_checksums.*` | string | 是 | 制品 sha256 | 非 `sha256:REPLACE_ME` |
| `deploy_user.name` | string | 是 | 普通部署用户名 | 非空（默认 `deploy`） |

## 实体 3：OptionalConfig（可选配置）

| 字段 | 类型 | 必填 | 说明 | 校验 |
|------|------|------|------|------|
| `pod_cidr/service_cidr/cluster_dns` | string | 否 | 网络参数 | 有默认值 |
| `artifact_download_proxy` | object | 否 | 下载代理 | 有默认值 |
| `os_support_matrix` | list | 否 | OS 支持矩阵 | 有默认值 |
| `paths/*` | string | 否 | 安装路径 | 有默认值 |
| `taint_control_plane` | bool | 否 | master 污点 | 有默认值 |
