# 数据模型：执行命令收敛到 Makefile

## 实体 1：MakeTarget（命令目标）

| 字段 | 类型 | 必填 | 说明 | 校验 |
|------|------|------|------|------|
| `name` | string | 是 | 目标名 | help/verify/bootstrap/deploy/scale/upgrade/renew-k8s-certs/renew-ssh-ca |
| `command` | string | 是 | 底层命令 | 映射现有 script/playbook |
| `required_vars` | list[string] | 否 | 必填变量 | 缺失时明确报错 |

## 实体 2：MakeVariable（命令参数）

| 字段 | 类型 | 必填 | 说明 | 校验 |
|------|------|------|------|------|
| `INVENTORY` | path | 否 | inventory 路径 | 有默认值，可覆盖 |
| `LIMIT` | string | 条件必填 | scale 限定节点 | scale 时非空 |
| `TARGET_VERSION` | string | 条件必填 | 升级目标版本 | upgrade 时非空 |
| `SSH_CA_KEY_PATH` | path | 条件必填 | SSH CA 私钥路径 | renew-ssh-ca 时非空 |
| `EXTRA_ARGS` | string | 否 | 透传 ansible 参数 | 可空 |
