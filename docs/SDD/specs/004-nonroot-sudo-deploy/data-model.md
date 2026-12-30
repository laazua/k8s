# 数据模型：使用普通用户完成 SSH CA 免密与集群部署

## 实体 1：DeployUser（部署用户）

| 字段 | 类型 | 必填 | 说明 | 校验 |
|------|------|------|------|------|
| `name` | string | 是 | 普通部署用户名 | 非空，合法 Linux 用户名 |
| `uid` | int | 否 | UID | 可选 |
| `groups` | list[string] | 否 | 附加组 | 可选 |
| `sudo_nopasswd` | bool | 是 | 是否免密 sudo | 部署场景必须为 true |
| `ssh_authorized_keys` | list[string] | 否 | 初始公钥 | 可选 |

## 实体 2：BootstrapConfig（引导配置）

| 字段 | 类型 | 必填 | 说明 | 校验 |
|------|------|------|------|------|
| `bootstrap_user` | string | 是 | 引导阶段登录用户 | 初始为 root |
| `deploy_user` | DeployUser | 是 | 目标部署用户 | 完整有效 |
| `ssh_ca_pub_key` | string/path | 否 | 信任的 CA 公钥 | 启用 CA 时必填 |

## 实体 3：AccessCredential（访问凭据）

| 字段 | 类型 | 必填 | 说明 | 校验 |
|------|------|------|------|------|
| `user` | string | 是 | 证书所属用户 | 必须等于 DeployUser.name |
| `cert_path` | path | 是 | 用户证书路径 | 存在且未过期 |
| `principal` | string | 是 | 证书 principal | 与 sudo/ssh 策略匹配 |
| `valid_until` | datetime | 是 | 到期时间 | 续签后后移 |
