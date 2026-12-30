# 契约：README 使用文档

`README.md` 必须包含以下章节（标题可微调，但语义必须覆盖）：

1. 项目简介（用途、范围、关键能力）
2. 项目结构（playbooks/roles/inventories/scripts/docs）
3. 前置条件（控制端依赖、目标主机、权限/网络）
4. 快速开始/配置说明（inventory、group_vars、版本、VIP、代理、校验和）
5. 部署
6. 扩容 worker
7. 升级（含支持范围：patch/逐个 minor，不跳级）
8. 证书续签（K8s 证书续签、SSH CA 用户证书续签）
9. 验证（本地验证与集群检查）
10. 支持矩阵与限制
11. 安全注意事项（敏感信息不入库）
12. 故障排查

## 命令契约

- 本地验证：`bash scripts/verify.sh`
- 部署：`ansible-playbook -i <inventory> playbooks/site.yml`
- 扩容：`ansible-playbook -i <inventory> playbooks/scale.yml --limit <new-node>`
- 升级：`ansible-playbook -i <inventory> playbooks/upgrade.yml -e target_kubernetes_version=<version>`
- K8s 证书续签：`ansible-playbook -i <inventory> playbooks/renew-k8s-certs.yml`
- SSH CA 续签：`ansible-playbook -i <inventory> playbooks/renew-ssh-ca.yml -e ssh_ca_key_path=<path>`
