# 契约：配置入口与必填项

## 用户可修改文件（唯一入口）

- `inventories/<env>/hosts.ini`
- `inventories/<env>/group_vars/all.yml`

> 不要求/不建议修改 `roles/*/defaults/main.yml`。

## 最少配置清单（必须确认）

1. `hosts.ini`：masters/nodes 的 `ansible_host` 与 `ansible_user={{ deploy_user.name }}`
2. `all.yml`：`control_plane_vip`
3. `all.yml`：`kubernetes_version`（及配套组件版本）
4. `all.yml`：`artifact_checksums.*` 为真实 `sha256:...`
5. `all.yml`：`deploy_user.name`（默认 `deploy`，按需修改）

## 校验契约

- preflight 在必填项缺失或 checksum 为 `REPLACE_ME` 时失败，并输出明确字段名。
- `bash scripts/verify.sh` 在默认示例结构下通过。
