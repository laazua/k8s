# 快速验证指南：更新项目使用文档

## 1. 文档存在性检查

```bash
test -f README.md
test -f docs/operations.md
test -f docs/support-matrix.md
```

## 2. 命令/路径一致性抽查

确认 `README.md` 中出现并可对应真实文件：
- `scripts/verify.sh`
- `inventories/sample/hosts.ini`
- `playbooks/site.yml`
- `playbooks/scale.yml`
- `playbooks/upgrade.yml`
- `playbooks/renew-k8s-certs.yml`
- `playbooks/renew-ssh-ca.yml`

## 3. 本地验证

```bash
bash scripts/verify.sh
```

**预期**：命令可执行；`yamllint`/`pytest`/`ansible-playbook --syntax-check` 按环境通过或明确 SKIP。

> 说明：后续 004 特性将引入“root 一次性引导 + 普通部署用户运维”模型，README 以最新流程为准。
