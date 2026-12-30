# 快速验证指南：配置项收敛

## 1. 最少配置
- 仅编辑 `inventories/sample/hosts.ini` 与 `inventories/sample/group_vars/all.yml`。
- 按“必填（必须修改）”填写 VIP、版本、checksums、部署用户名。

## 2. 本地验证
```bash
bash scripts/verify.sh
```
**预期**：通过。

## 3. 前置检查（目标环境）
```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/site.yml --tags preflight
```
**预期**：缺失必填项时明确报错字段；配置完整时通过。
