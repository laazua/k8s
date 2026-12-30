---
description: 使用简体中文生成可执行任务列表，同时保留 Spec Kit 核心工作流。
strategy: wrap
handoffs:
  - label: Analyze For Consistency
    agent: speckit.analyze
    prompt: Run a project analysis for consistency
    send: true
  - label: Implement Project
    agent: speckit.implement
    prompt: Start the implementation in phases
    send: true
---

# 简体中文输出约束

执行下面的 Spec Kit 核心命令时：

1. `tasks.md` 的阶段标题、任务描述、依赖说明、并行执行建议和实施策略必须使用简体中文（zh-CN）。
2. 按核心命令规定的格式输出任务行。保留复选框、任务 ID、`[P]`、`[US1]` 等标记，以及准确的文件路径。
3. 引用 `data-model.md` 中的字段约束时，保留准确的 `Entity.field`。代码、命令、文件路径、API 路径、类型和字段名、库与框架正式名称保持原样。
4. 用户明确指定其他输出语言时，按指定语言书写，并保留上游规定的固定格式和标记。

{CORE_TEMPLATE}
