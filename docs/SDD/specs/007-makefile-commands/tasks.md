---

description: "执行命令收敛到 Makefile 任务清单"
---

# 任务：执行命令收敛到 Makefile

**输入**：来自 `/specs/007-makefile-commands/` 的设计文档  
**前置条件**：`plan.md`（必需）、`spec.md`（必需）、`research.md`、`data-model.md`、`contracts/`

**测试**：按宪章 TDD 要求，先补契约测试再实现。

## 阶段 1：用户故事 1 - 通过统一入口执行常用操作（优先级：P1）🎯 MVP

**独立测试**：`make help` 显示目标；`make verify` 通过；缺失必填变量时报错。

- [X] T001 [P] [US1] 在 `tests/integration/test_makefile_contract.py` 中编写失败测试：校验 `Makefile` 存在且包含 help/verify/bootstrap/deploy/scale/upgrade/renew-k8s-certs/renew-ssh-ca 目标（覆盖 `data-model.md`：`MakeTarget.name`）
- [X] T002 [P] [US1] 在 `tests/integration/test_makefile_contract.py` 中补充失败测试：校验 `INVENTORY/LIMIT/TARGET_VERSION/SSH_CA_KEY_PATH` 参数约束（覆盖 `data-model.md`：`MakeVariable.*`）
- [X] T003 [US1] 在 `Makefile` 中实现统一命令入口与参数校验（落实 `data-model.md`：`MakeTarget.name`、`MakeTarget.required_vars`、`MakeVariable.INVENTORY`、`MakeVariable.LIMIT`、`MakeVariable.TARGET_VERSION`、`MakeVariable.SSH_CA_KEY_PATH`）
- [X] T004 [P] [US1] 在 `README.md` 中更新常用操作为 `make ...` 示例（保留底层命令说明）
- [X] T005 [P] [US1] 在 `docs/operations.md` 中更新常用操作为 `make ...` 示例
- [X] T006 [US1] 运行 `make help`、`make verify` 和 `bash scripts/verify.sh` 验证通过

## 依赖关系与执行顺序

- T001/T002 → T003 → T006；T004/T005 可与 T003 并行。

## 实施策略

- MVP 即全部范围：完成 T001-T006。
