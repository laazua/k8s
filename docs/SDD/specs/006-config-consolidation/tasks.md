---

description: "配置项收敛任务清单"
---

# 任务：配置项收敛

**输入**：来自 `/specs/006-config-consolidation/` 的设计文档  
**前置条件**：`plan.md`（必需）、`spec.md`（必需）、`research.md`、`data-model.md`、`contracts/`

**测试**：按宪章 TDD 要求，先补契约测试再实现。

**组织方式**：按用户故事分组。

## 格式：`[ID] [P?] [Story] 描述`

## 阶段 1：初始化（共享准备）

**目的**：确认现有配置入口与散落点。

- [X] T001 梳理 `inventories/sample/group_vars/all.yml`、`inventories/sample/hosts.ini`、`roles/*/defaults/main.yml` 与 `README.md` 的配置项现状
- [X] T002 [P] 在 `tests/integration/test_config_contract.py` 中创建配置契约测试骨架（覆盖 `contracts/config-contract.md`）

---

## 阶段 2：基础能力（阻塞前置条件）

**目的**：先定义失败测试与必填项校验基线。

- [X] T003 在 `tests/integration/test_config_contract.py` 中编写失败测试：校验 `inventories/sample/group_vars/all.yml` 含“必填/可选”分区与必填字段（覆盖 `data-model.md`：`RequiredConfig.control_plane_vip`、`RequiredConfig.kubernetes_version`、`RequiredConfig.artifact_checksums.*`、`RequiredConfig.deploy_user.name`）
- [X] T004 [P] 在 `tests/integration/test_preflight_required_config.py` 中编写失败测试：校验 `roles/preflight/tasks/main.yml` 对 checksum 占位符（`REPLACE_ME`）给出明确失败
- [X] T005 在 `roles/preflight/tasks/main.yml` 中增加必填配置校验（checksum 非 `REPLACE_ME`、关键字段非空），落实 `data-model.md`：`RequiredConfig.control_plane_vip`、`RequiredConfig.kubernetes_version`、`RequiredConfig.artifact_checksums.*`

**检查点**：必填项校验可执行。

---

## 阶段 3：用户故事 1 - 单入口完成必填配置（优先级：P1）🎯 MVP

**目标**：用户只改 `hosts.ini` + `group_vars/all.yml`，必填项集中可见。

**独立测试**：阅读示例配置即可找到必填/可选分区；`bash scripts/verify.sh` 通过。

### 用户故事 1 的实现

- [X] T006 [US1] 重组 `inventories/sample/group_vars/all.yml` 为“必填（必须修改）/可选（有默认值）”分区，并保留现有变量名（落实 `data-model.md`：`ConfigEntryPoint.vars_file`、`RequiredConfig.*`、`OptionalConfig.*`）
- [X] T007 [P] [US1] 在 `inventories/sample/hosts.ini` 补充注释，明确其为主机入口且 `ansible_user` 与 `deploy_user.name` 一致（落实 `data-model.md`：`ConfigEntryPoint.hosts_file`）
- [X] T008 [US1] 在 `README.md` 增加“最少配置清单（只改 2 个文件）”与必填/可选说明（对齐 `contracts/config-contract.md`）
- [X] T009 [US1] 在 `docs/operations.md` 增加配置入口与优先级说明（不要求修改 `roles/*/defaults/main.yml`）

**检查点**：US1 文档与配置入口可独立使用。

---

## 阶段 4：用户故事 2 - 可选配置有默认值且不打扰（优先级：P2）

**目标**：可选项有默认值，用户无需改 role defaults。

**独立测试**：README/docs 不指引修改 role defaults；默认示例验证通过。

### 用户故事 2 的实现

- [X] T010 [US2] 检查并在 `README.md`、`docs/operations.md` 中明确“可选项保持默认即可、不要修改 `roles/*/defaults/main.yml`”（覆盖 `data-model.md`：`OptionalConfig.*`）
- [X] T011 [P] [US2] 在 `tests/integration/test_config_contract.py` 中补充断言：README 包含“2 个文件/最少配置清单”且不要求修改 role defaults

**检查点**：US2 完成。

---

## 阶段 5：完善与横切关注点

- [X] T012 运行 `bash scripts/verify.sh` 并确保通过
- [X] T013 [P] 更新 `specs/006-config-consolidation/quickstart.md` 核对结果（如有必要）

---

## 依赖关系与执行顺序

- 阶段 1 → 阶段 2 → US1 → US2 → 阶段 5。
- US1 为 MVP。

## 并行示例：用户故事 1

```bash
Task: "T007 [US1] 在 inventories/sample/hosts.ini 补充注释"
Task: "T008 [US1] 在 README.md 增加最少配置清单"
```

## 实施策略

### MVP 优先
1. 完成 T001-T005。
2. 完成 T006-T009。
3. 运行 `scripts/verify.sh`。

## 备注

- 所有任务遵循 checklist 格式。
- 不引入新配置系统；不提交敏感信息。
