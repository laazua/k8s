# 实施计划：执行命令收敛到 Makefile

**分支**：`007-makefile-commands` | **日期**：2026-12-30 | **规格**：[spec.md](./spec.md)
**输入**：来自 `/specs/007-makefile-commands/spec.md` 的功能规格

## 摘要

新增仓库根目录 `Makefile`，将 verify/bootstrap/deploy/scale/upgrade/renew 等常用命令收敛为统一入口；通过 `INVENTORY/LIMIT/TARGET_VERSION/SSH_CA_KEY_PATH` 等变量传参并做必填校验；同步更新 README/docs。

## 技术背景

**语言 / 版本**：GNU Make、Bash、Markdown  
**主要依赖**：现有 `scripts/verify.sh`、`playbooks/*.yml`  
**存储**：N/A  
**测试**：`make verify`、`bash scripts/verify.sh`、pytest 契约测试  
**目标平台**：Linux/macOS（含 make）  
**项目类型**：Ansible 自动化项目  
**约束**：不硬编码敏感信息；不改变 playbook 逻辑；保持底层命令可用  
**规模 / 范围**：`Makefile`、`README.md`、`docs/operations.md`、测试

## 宪章检查

| 原则 | 结论 | 说明 |
|------|------|------|
| I. 二进制部署与环境通用性 | 通过 | 仅封装入口 |
| II. Ansible Role 模块化与幂等性 | 通过 | 不改 role |
| III. 测试优先（TDD） | 通过 | 补 Makefile 契约测试 |
| IV. 集群安全与高可用基线 | 通过 | 不存敏感信息 |
| V. 可运维性与可扩展性 | 通过 | 统一运维入口 |

## 项目结构

```text
specs/007-makefile-commands/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
└── tasks.md
```

```text
Makefile                 # 新增
README.md                # 更新命令示例
docs/operations.md       # 更新命令示例
tests/integration/test_makefile_contract.py
```

## Phase 0：研究与决策

- 决策：Makefile 仅封装现有脚本/playbook，不复制逻辑。
- 决策：必填变量缺失时 `$(error ...)` 明确失败。
- 决策：`INVENTORY` 默认 `inventories/sample/hosts.ini`（可覆盖）。

## Phase 1：设计与契约

- data-model：MakeTarget、MakeVariable。
- contracts：目标与参数契约。
- quickstart：`make help`/`make verify`/参数校验。

## 宪章检查（Phase 1 后复核）

通过，无违反项。
