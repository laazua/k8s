# 实施计划：更新项目使用文档

**分支**：`002-update-usage-docs` | **日期**：2026-12-30 | **规格**：[spec.md](./spec.md)
**输入**：来自 `/specs/002-update-usage-docs/spec.md` 的功能规格

## 摘要

为仓库补齐面向使用者的入口文档（`README.md`），并与现有 `docs/operations.md`、`docs/support-matrix.md`、`quickstart`/contracts 保持一致。文档覆盖前置条件、配置说明、部署/扩容/升级/续签操作、验证与排障，确保新用户可按文档独立完成首次部署与日常运维。

## 技术背景

**语言 / 版本**：Markdown（文档）；仓库现有 Ansible/YAML/Bash 作为被说明对象  
**主要依赖**：现有仓库内容（`playbooks/`、`inventories/sample/`、`scripts/verify.sh`、`docs/operations.md`）  
**存储**：文件系统（Markdown 文档）  
**测试**：`scripts/verify.sh`（含 yamllint + ansible-playbook --syntax-check + pytest）；文档命令路径人工/脚本抽查  
**目标平台**：Linux/macOS 控制端，面向 Ansible 运维人员  
**项目类型**：文档更新（无运行时代码变更）  
**性能目标**：用户 15 分钟内可定位首次部署所需配置（SC-001）  
**约束**：不新增未实现功能；命令/路径必须与仓库一致；不泄露敏感信息；遵循宪章可运维性与安全要求  
**规模 / 范围**：新增/更新 `README.md`，必要时微调 `docs/operations.md` 引导

## 宪章检查

*门禁：必须在阶段 0 研究开始前通过，并在阶段 1 设计完成后重新检查。*

| 原则 | 门禁要求 | 计划符合性 | 状态 |
|------|----------|------------|------|
| I. 二进制部署与环境通用性 | 文档需体现通用性/代理/版本配置 | README 将说明版本、OS 矩阵、代理与校验和配置 | 通过 |
| II. Ansible Role 模块化与幂等性 | 文档需反映 role/playbook 入口 | README 将列出 playbook 入口与目录结构 | 通过 |
| III. 测试优先（TDD） | 变更需可验证 | 使用现有 `scripts/verify.sh` 与路径/命令核对作为验证 | 通过 |
| IV. 集群安全与高可用基线 | 文档需包含 HA/安全/续签约束 | README 将说明 HA、master 不调度业务、证书/SSH CA 续签与敏感信息禁入库 | 通过 |
| V. 可运维性与可扩展性 | 文档需覆盖升级/扩容/排障 | README 将覆盖部署/扩容/升级/续签/排障与支持限制 | 通过 |

**门禁结论（Phase 0 前）**：通过。

## 项目结构

### 文档（本功能）

```text
specs/002-update-usage-docs/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
└── tasks.md              # 由 /speckit.tasks 生成
```

### 源代码（仓库根目录）

```text
README.md                 # 本功能主要交付物（新增/更新）
docs/
├── operations.md         # 既有运维说明（必要时对齐）
├── support-matrix.md     # 既有支持矩阵
└── verification-evidence.md
inventories/sample/       # 文档引用的配置示例
playbooks/                # 文档引用的操作入口
scripts/verify.sh         # 文档引用的验证入口
```

**结构决策**：不新增代码目录；仅更新文档文件并确保与现有仓库结构一致。

## Phase 0：研究与决策

- 确认 README 应作为入口，`docs/operations.md` 作为运维细节补充。
- 确认命令以 `scripts/verify.sh` 和 `playbooks/*.yml` 为准。
- 确认必须显式写明升级限制（patch/逐个 minor）与敏感信息不入库。

## Phase 1：设计与契约

- `data-model.md`：定义文档章节与运维场景的映射。
- `contracts/`：定义 README 必须包含的章节契约。
- `quickstart.md`：定义文档验收步骤（命令/路径抽查）。

## 宪章检查（Phase 1 后复核）

通过。文档方案不引入宪章违反项。

## 复杂度追踪

无。
