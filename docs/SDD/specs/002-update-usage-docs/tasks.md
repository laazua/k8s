---

description: "更新项目使用文档任务清单"
---

# 任务：更新项目使用文档

**输入**：来自 `/specs/002-update-usage-docs/` 的设计文档  
**前置条件**：`plan.md`（必需）、`spec.md`（必需）、`research.md`、`data-model.md`、`contracts/`、`quickstart.md`

**测试**：未要求专门测试任务；通过 `quickstart.md` 的命令/路径抽查与 `scripts/verify.sh` 进行验证。

**组织方式**：按用户故事分组，使每个故事都能独立实现和检查。

## 格式：`[ID] [P?] [Story] 描述`

- **[P]**：可并行执行（不同文件，且彼此无依赖）
- **[Story]**：任务所属用户故事（例如 `US1`、`US2`、`US3`）
- 描述中包含准确文件路径

## 阶段 1：初始化（共享准备）

**目的**：确认文档范围与现有事实来源。

- [X] T001 梳理现有文档与入口（`README.md`、`docs/operations.md`、`docs/support-matrix.md`、`scripts/verify.sh`、`playbooks/*.yml`）并确定更新范围
- [X] T002 [P] 核对 `contracts/readme-contract.md` 与 `specs/002-update-usage-docs/data-model.md` 中 `UsageDocument`/`OperationScenario` 的章节要求

---

## 阶段 2：基础能力（阻塞前置条件）

**目的**：建立 README 骨架，供各故事填充。

- [X] T003 在 `README.md` 中创建文档骨架（项目简介、结构、前置条件、配置、部署/运维、验证、排障、安全），覆盖 `data-model.md`：`UsageDocument.title`、`UsageDocument.purpose`

**检查点**：README 骨架就绪，可按用户故事补充内容。

---

## 阶段 3：用户故事 1 - 新用户按文档完成首次部署（优先级：P1）🎯 MVP

**目标**：让新用户按文档完成首次部署准备与执行。

**独立测试**：仅阅读 `README.md` 即可找到前置条件、配置项、部署命令与验收步骤。

### 用户故事 1 的实现

- [X] T004 [US1] 在 `README.md` 编写前置条件与环境要求章节（控制端/目标主机/权限/网络），落实 `data-model.md`：`UsageDocument.prerequisites`
- [X] T005 [US1] 在 `README.md` 编写配置说明（`inventories/sample/hosts.ini`、`inventories/sample/group_vars/all.yml`、版本/VIP/代理/校验和），落实 `data-model.md`：`UsageDocument.config_guide`
- [X] T006 [US1] 在 `README.md` 编写首次部署步骤与验证方法（`playbooks/site.yml`、`scripts/verify.sh`、集群检查），落实 `data-model.md`：`OperationScenario.name`、`OperationScenario.entrypoint`、`OperationScenario.inputs`、`OperationScenario.expected_result`

**检查点**：US1 可独立满足首次部署文档需求。

---

## 阶段 4：用户故事 2 - 运维人员按文档执行日常运维（优先级：P2）

**目标**：覆盖扩容、升级、证书续签的日常运维说明。

**独立测试**：仅阅读 `README.md` 即可找到 4 类运维操作入口、限制与验证方式。

### 用户故事 2 的实现

- [X] T007 [US2] 在 `README.md` 编写扩容与升级章节（`playbooks/scale.yml`、`playbooks/upgrade.yml`，含 patch/逐个 minor 限制），落实 `data-model.md`：`UsageDocument.operations`
- [X] T008 [US2] 在 `README.md` 编写 K8s 证书续签与 SSH CA 用户证书续签章节（`playbooks/renew-k8s-certs.yml`、`playbooks/renew-ssh-ca.yml`），落实 `data-model.md`：`UsageDocument.security_notes`

**检查点**：US2 可独立满足日常运维文档需求。

---

## 阶段 5：用户故事 3 - 维护者快速定位文档入口（优先级：P3）

**目标**：让维护者快速理解项目结构、支持范围与验证入口。

**独立测试**：新贡献者阅读 `README.md` 可找到目录结构、支持矩阵与验证命令。

### 用户故事 3 的实现

- [X] T009 [US3] 在 `README.md` 编写项目结构、支持矩阵与限制说明（引用 `docs/support-matrix.md`、`docs/operations.md`），落实 `data-model.md`：`UsageDocument.purpose`
- [X] T010 [US3] 在 `README.md` 编写故障排查与安全注意事项（工具缺失、连接失败、版本不支持、敏感信息不入库），落实 `data-model.md`：`UsageDocument.troubleshooting`、`UsageDocument.security_notes`

**检查点**：US3 可独立满足维护者入口需求。

---

## 阶段 6：完善与横切关注点

**目的**：确保文档与仓库事实一致。

- [X] T011 [P] 对齐 `docs/operations.md` 与 `README.md` 的命令/路径表述（如有偏差）
- [X] T012 按 `specs/002-update-usage-docs/quickstart.md` 执行命令/路径抽查并运行 `bash scripts/verify.sh`

---

## 依赖关系与执行顺序

- **阶段 1 → 阶段 2**：先确认范围与契约，再建 README 骨架。
- **阶段 2 → US1/US2/US3**：骨架完成后可按优先级推进。
- **US1（P1）**：优先完成，作为 MVP。
- **US2/US3**：依赖阶段 2；内容写入同一 `README.md`，建议串行合并，避免冲突。
- **阶段 6**：在所选故事完成后执行。

## 并行示例：用户故事 2

```bash
# US2 两个章节写入同一 README.md，建议串行执行：
Task: "T007 [US2] 在 README.md 编写扩容与升级章节"
Task: "T008 [US2] 在 README.md 编写证书续签章节"
```

## 实施策略

### MVP 优先（仅 US1）

1. 完成 T001-T003。
2. 完成 T004-T006。
3. 按 quickstart 抽查首次部署路径。

### 增量交付

1. US1：首次部署可用。
2. US2：日常运维可用。
3. US3：维护入口与排障完善。
4. 最后统一抽查命令与路径。

## 备注

- 所有任务均遵循 checklist 格式。
- 不引入未实现功能；命令/路径以仓库实际文件为准。
