# 契约：Makefile 命令入口

## 目标

```bash
make help
make verify
make bootstrap INVENTORY=inventories/<env>/hosts.ini
make deploy INVENTORY=inventories/<env>/hosts.ini
make scale INVENTORY=inventories/<env>/hosts.ini LIMIT=<node>
make upgrade INVENTORY=inventories/<env>/hosts.ini TARGET_VERSION=<version>
make renew-k8s-certs INVENTORY=inventories/<env>/hosts.ini
make renew-ssh-ca INVENTORY=inventories/<env>/hosts.ini SSH_CA_KEY_PATH=/secure/ssh_ca
```

## 行为契约

- `verify` 调用 `scripts/verify.sh`。
- 其他目标调用对应 `playbooks/*.yml`。
- 缺少必填变量时输出明确错误并返回非 0。
