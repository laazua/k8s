---

description: "部署用户名可配置任务清单"
---

# 任务：部署用户名可配置

**输入**：来自 `/specs/005-configurable-deploy-user/` 的设计文档  
**前置条件**：`plan.md`（必需）、`spec.md`（必需）

## 格式：`[ID] [P?] [Story] 描述`

## 阶段 1：用户故事 1 - 使用自定义部署用户名（优先级：P1）🎯 MVP

**目标**：消除硬编码 `deploy`，统一引用 `deploy_user.name`，保持默认兼容。

**独立测试**：`bash scripts/verify.sh` 通过；inventory 使用 `{{ deploy_user.name }}`。

- [X] T001 [US1] 在 `inventories/sample/hosts.ini` 中将 `ansible_user` 改为引用 `{{ deploy_user.name }}`（落实 `DeployUser.name` 配置源）
- [X] T002 [P] [US1] 在 `README.md` 中更新示例与说明，展示通过 `deploy_user.name` 配置部署用户名
- [X] T003 [P] [US1] 在 `docs/operations.md` 与 `playbooks/bootstrap.yml` 中更新说明/注释，引用 `deploy_user.name`
- [X] T004 [US1] 在 `tests/integration/test_inventory_nonroot_contract.py` 中更新断言，校验 inventory 使用可配置引用而非硬编码 `deploy`
- [X] T005 [US1] 运行 `bash scripts/verify.sh` 验证回归通过

## 依赖关系与执行顺序

- T001 → T004 → T005；T002/T003 可并行。

## 实施策略

- MVP 即全部范围：完成 T001-T005。
