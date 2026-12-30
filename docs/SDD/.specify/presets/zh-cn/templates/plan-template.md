# 实施计划：[功能]

**分支**：`[###-feature-name]` | **日期**：[DATE] | **规格**：[link]

**输入**：来自 `/specs/[###-feature-name]/spec.md` 的功能规格

**说明**：此模板由 `__SPECKIT_COMMAND_PLAN__` 命令填写，执行流程见该命令的定义。

## 摘要

[从功能规格提取主要需求，并写明研究得出的技术方案]

## 技术背景

<!--
  操作要求：用项目的实际技术细节替换本节内容。
  此结构仅供参考，用于指导迭代过程。
-->

**语言 / 版本**：[例如 Python 3.11、Swift 5.9、Rust 1.75，或 NEEDS CLARIFICATION]

**主要依赖**：[例如 FastAPI、UIKit、LLVM，或 NEEDS CLARIFICATION]

**存储**：[如适用，例如 PostgreSQL、CoreData、文件，或 N/A]

**测试**：[例如 pytest、XCTest、cargo test，或 NEEDS CLARIFICATION]

**目标平台**：[例如 Linux 服务器、iOS 15+、WASM，或 NEEDS CLARIFICATION]

**项目类型**：[例如 library/cli/web-service/mobile-app/compiler/desktop-app，或 NEEDS CLARIFICATION]

**性能目标**：[按应用领域填写，例如 1000 req/s、10k lines/sec、60 fps，或 NEEDS CLARIFICATION]

**约束**：[按应用领域填写，例如 p95 <200ms、内存 <100MB、支持离线，或 NEEDS CLARIFICATION]

**规模 / 范围**：[按应用领域填写，例如 1 万用户、100 万行代码、50 个界面，或 NEEDS CLARIFICATION]

## 宪章检查

*门禁：必须在阶段 0 研究开始前通过，并在阶段 1 设计完成后重新检查。*

[根据宪章文件确定门禁条件]

## 项目结构

### 文档（本功能）

```text
specs/[###-feature]/
├── plan.md              # 本文件（__SPECKIT_COMMAND_PLAN__ 命令输出）
├── research.md          # 阶段 0 输出（__SPECKIT_COMMAND_PLAN__ 命令）
├── data-model.md        # 阶段 1 输出（__SPECKIT_COMMAND_PLAN__ 命令）
├── quickstart.md        # 阶段 1 输出（__SPECKIT_COMMAND_PLAN__ 命令）
├── contracts/           # 阶段 1 输出（__SPECKIT_COMMAND_PLAN__ 命令）
└── tasks.md             # 阶段 2 输出（由 __SPECKIT_COMMAND_TASKS__ 命令创建，__SPECKIT_COMMAND_PLAN__ 不创建此文件）
```

### 源代码（仓库根目录）
<!--
  操作要求：用本功能的具体目录结构替换下面的示例目录树。
  删除未用的选项，并用真实路径展开所选结构（例如 apps/admin、packages/something）。
  交付的实施计划中不得保留选项标签。
-->

```text
# [未使用则删除] 选项 1：单项目（默认）
src/
├── models/
├── services/
├── cli/
└── lib/

tests/
├── contract/
├── integration/
└── unit/

# [未使用则删除] 选项 2：Web 应用（检测到前端和后端时）
backend/
├── src/
│   ├── models/
│   ├── services/
│   └── api/
└── tests/

frontend/
├── src/
│   ├── components/
│   ├── pages/
│   └── services/
└── tests/

# [未使用则删除] 选项 3：移动端 + API（检测到 iOS 或 Android 时）
api/
└── [与上述 backend 相同]

ios/ 或 android/
└── [平台相关结构：功能模块、界面流程、平台测试]
```

**结构决策**：[记录所选结构，并引用上面列出的实际目录]

## 复杂度追踪

> **仅当宪章检查发现必须说明理由的违反项时填写**

| 违反项 | 为什么需要 | 为什么拒绝更简单的方案 |
|-------|-----------|----------------------|
| [例如第 4 个项目] | [当前需求] | [为什么 3 个项目不够] |
| [例如仓储模式] | [具体问题] | [为什么直接访问数据库不够] |
