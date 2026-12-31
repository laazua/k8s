# 运维操作

## 执行身份基线
- `root` 仅用于一次性引导（创建普通部署用户、配置免密 sudo、安装 SSH 信任/CA 公钥）。
- 引导完成后，部署/扩容/升级/证书续签统一使用普通部署用户（由 `deploy_user.name` 配置，默认 `deploy`，`ansible_become: true`）。

## 管理节点 kubeconfig 迁移
- 将 `admin.conf` 迁移到独立管理节点：见 [`docs/adminconf-migration.md`](adminconf-migration.md)。

## 配置入口（仅 2 个文件）
- `inventories/<env>/hosts.ini`：主机、IP、连接用户（`ansible_user={{ deploy_user.name }}`）。
- `inventories/<env>/group_vars/all.yml`：集群参数（按“必填/可选”分区填写）。
- 不建议修改 `roles/*/defaults/main.yml`；可选项保持默认即可，需要覆盖时在 `group_vars/all.yml` 调整。

## 前置（最少配置）
- 复制 `inventories/sample` 为实际环境 inventory。
- 仅修改 2 个文件：`hosts.ini` + `group_vars/all.yml`。
- 在 `group_vars/all.yml` 填写必填项：`control_plane_vip`、`kubernetes_version`、`deploy_user.name`。
- 制品校验模式（`artifact_checksum_mode`）：
  - `auto`（默认）：无需手工回填 sha256；下载时自动计算并生成 manifest（默认 `{{ artifact_cache_dir }}/checksums-manifest.yml`）。
  - `strict`（离线/锁定）：必须预置完整 `artifact_checksums`（真实 sha256，禁止 `REPLACE_ME`）。
- 首次引导前确认目标主机可用 root 或等效初始管理账号访问。

## 一次性引导（root）
```bash
make bootstrap INVENTORY=inventories/<env>/hosts.ini EXTRA_ARGS='-u root -k'
# 或：ansible-playbook -i inventories/<env>/hosts.ini playbooks/bootstrap.yml -u root -k
```
完成后切换/确认 `ansible_user` 为普通部署用户，并确保其具备免密 sudo。

## SSH CA 用户证书签发（普通部署用户）
```bash
make renew-ssh-ca INVENTORY=inventories/<env>/hosts.ini SSH_CA_KEY_PATH=/secure/ssh_ca
# 或：ansible-playbook -i inventories/<env>/hosts.ini playbooks/renew-ssh-ca.yml -e ssh_ca_key_path=/secure/ssh_ca
```

## 部署
```bash
make deploy INVENTORY=inventories/<env>/hosts.ini
# 或：ansible-playbook -i inventories/<env>/hosts.ini playbooks/site.yml
```

## 扩容节点
1. 在 `inventories/<env>/hosts.ini` 增加节点（使用普通部署用户）。
2. 执行：
```bash
make scale INVENTORY=inventories/<env>/hosts.ini LIMIT=<new-node>
# 或：ansible-playbook -i inventories/<env>/hosts.ini playbooks/scale.yml --limit <new-node>
```

## 升级
- 仅支持 patch 或逐个 minor 升级；不支持跨多个 minor 跳级。
```bash
make upgrade INVENTORY=inventories/<env>/hosts.ini TARGET_VERSION=1.30.3
# 或：ansible-playbook -i inventories/<env>/hosts.ini playbooks/upgrade.yml -e target_kubernetes_version=1.30.3
```

## 证书续签
K8s 组件证书：
```bash
make renew-k8s-certs INVENTORY=inventories/<env>/hosts.ini
# 或：ansible-playbook -i inventories/<env>/hosts.ini playbooks/renew-k8s-certs.yml
```
SSH CA 用户证书（运维访问）：
```bash
make renew-ssh-ca INVENTORY=inventories/<env>/hosts.ini SSH_CA_KEY_PATH=/secure/ssh_ca
# 或：ansible-playbook -i inventories/<env>/hosts.ini playbooks/renew-ssh-ca.yml -e ssh_ca_key_path=/secure/ssh_ca
```

## 代理配置
在 `group_vars/all.yml` 设置：
```yaml
artifact_download_proxy:
  http_proxy: http://proxy.example:8080
  https_proxy: http://proxy.example:8080
  no_proxy: 127.0.0.1,localhost,10.0.0.0/8,.svc,.cluster.local
```

## 制品校验（自动/预置）

自动生成 manifest（可选，便于锁定/审计）：
```bash
make fetch-checksums INVENTORY=inventories/<env>/hosts.ini
```

- `auto`：信任首次下载来源并自动计算 sha256；建议在可信网络/官方源执行后将 manifest 纳入审计。
- `strict`：适用于离线或高安全场景，需预置完整 `artifact_checksums`。

## 失败处理
- preflight 不通过：修复 OS/架构/连通性/必备命令后重试。
- checksum 不匹配：确认制品版本/来源；`strict` 模式下更新 `artifact_checksums` 为正确 sha256，`auto` 模式下清理缓存后重试。
- 版本不支持：调整到兼容矩阵允许的版本或补充矩阵后验证。
