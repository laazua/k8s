---
description: 使用简体中文澄清规格中的关键歧义，同时保留 Spec Kit 核心工作流。
strategy: wrap
handoffs:
  - label: Build Technical Plan
    agent: speckit.plan
    prompt: Create a plan for the spec. I am building with...
---

# 简体中文输出约束

执行下面的 Spec Kit 核心命令时：

1. 面向人的问题正文、选项说明、解释和总结默认使用简体中文（zh-CN）。交互提问保留官方格式 `**Question:** <问题>?` 或 `**Question:** <问题>? (FR-023)`，包括 `**Question:**` 标签和半角问号。
2. 回写 `spec.md` 时，保留核心命令规定的 `## Clarifications`、`### Session YYYY-MM-DD` 和 `- Q: <question> → A: <final answer>` 格式。问题和答案遵循当前输出语言，日期和格式标记保持原样。
3. 保留代码、路径、API、协议、类型名、字段名以及 `FR-001`、`SC-001`、`US1` 等稳定标识。
4. 技术术语首次出现时可使用“中文名称（English Term）”。
5. 用户明确指定其他输出语言时，按指定语言书写，并保留上游规定的固定格式和标记。

{CORE_TEMPLATE}
