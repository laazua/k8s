---
description: 使用简体中文生成或更新项目宪章，同时保留 Spec Kit 核心工作流。
strategy: wrap
handoffs:
  - label: Build Specification
    agent: speckit.specify
    prompt: Implement the feature specification based on the updated constitution. I want to build...
---

# 简体中文输出约束

执行下面的 Spec Kit 核心命令时：

1. 项目宪章的原则、治理规则、说明、同步影响报告和总结使用简体中文（zh-CN）。
2. 保留版本号、日期、代码、路径、协议、技术标识和正式产品名称原样。
3. 用户明确指定其他输出语言时，按指定语言书写，并保留上游规定的固定格式和标记。

{CORE_TEMPLATE}
