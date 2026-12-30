# 验收证据（本地验证）

**日期**：2026-12-30  
**环境**：本地仓库 `/opt/codes/k8s`，Ansible 位于 `/home/zhangsan/ansible`

## 执行命令

```bash
bash scripts/verify.sh
```

## 结果摘要

- `yamllint`：通过
- `ansible-lint`：未安装（脚本明确 SKIP）
- `ansible-playbook --syntax-check`：通过（`renew-k8s-certs.yml`、`renew-ssh-ca.yml`、`scale.yml`、`site.yml`、`upgrade.yml`）
- `pytest`：`18 passed`

## 说明

- 本次为本地静态/契约/语法层验证。
- 真实多节点部署、扩容、升级、续签验收需在具备目标主机与制品/凭据的环境中执行，并补充集群状态与证据日志。
