# 研究与决策：执行命令收敛到 Makefile

## 决策 1：薄封装
- **Decision**：Makefile 只调用现有 `scripts/verify.sh` 与 `ansible-playbook`。
- **Rationale**：满足 FR-001/FR-005，避免双份逻辑。
- **Alternatives considered**：重写脚本逻辑进 Makefile（拒绝）。

## 决策 2：参数校验
- **Decision**：对 `LIMIT`、`TARGET_VERSION`、`SSH_CA_KEY_PATH` 在对应目标中强制校验。
- **Rationale**：满足 FR-003/边界情况。
- **Alternatives considered**：运行时才由 ansible 报错（拒绝，提示不清）。

## 决策 3：默认值
- **Decision**：`INVENTORY?=inventories/sample/hosts.ini`；敏感值无默认。
- **Rationale**：本地验证方便且不泄露敏感信息。
- **Alternatives considered**：无默认（对 verify 不友好）。
