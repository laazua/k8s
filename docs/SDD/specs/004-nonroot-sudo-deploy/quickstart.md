# 快速验证指南：使用普通用户完成 SSH CA 免密与集群部署

## 1. 准备
- 在 inventory 中保留 root 引导配置（仅一次性）。
- 配置 `deploy_user` 变量。

## 2. 一次性引导
```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/bootstrap.yml
```
**预期**：普通用户创建成功，可免密 sudo。

## 3. 签发普通用户 SSH 证书并切换 inventory
- 执行 SSH CA 签发流程。
- 将 `ansible_user` 切换为普通部署用户。

## 4. 部署验证
```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/site.yml
```
**预期**：无需 root 登录、无需交互 sudo 密码，部署可执行。

## 5. 回归验证
```bash
bash scripts/verify.sh
```
