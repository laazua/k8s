# 快速验证指南：执行命令收敛到 Makefile

## 1. 查看帮助
```bash
make help
```
**预期**：列出主要目标与变量。

## 2. 本地验证
```bash
make verify
```
**预期**：与 `bash scripts/verify.sh` 一致通过。

## 3. 参数校验
```bash
make scale
make upgrade
make renew-ssh-ca
```
**预期**：分别提示缺少 `LIMIT` / `TARGET_VERSION` / `SSH_CA_KEY_PATH`，退出码非 0。
