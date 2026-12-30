# 实施计划：部署用户名可配置

**分支**：`005-configurable-deploy-user` | **日期**：2026-12-30 | **规格**：[spec.md](./spec.md)
**输入**：来自 `/specs/005-configurable-deploy-user/spec.md` 的功能规格

## 摘要

将示例 inventory、文档与注释中写死的 `deploy` 用户名改为引用 `deploy_user.name`（默认值仍为 `deploy`），保持角色默认值兼容，不改业务逻辑。

## 技术背景

**语言 / 版本**：YAML、Markdown、INI（Ansible inventory）  
**主要依赖**：现有 Ansible roles/playbooks  
**存储**：N/A  
**测试**：`bash scripts/verify.sh`  
**目标平台**：Linux + Ansible 控制端  
**项目类型**：Ansible 自动化项目  
**约束**：不破坏默认行为；最小改动  
**规模 / 范围**：`inventories/sample/hosts.ini`、`README.md`、`docs/operations.md`、`playbooks/bootstrap.yml`、测试

## 宪章检查

通过（无原则冲突；保持幂等/安全基线）。

## 项目结构

```text
specs/005-configurable-deploy-user/
├── spec.md
├── plan.md
└── tasks.md
```

## 设计

- 统一配置源：`deploy_user.name`（`inventories/sample/group_vars/all.yml`）。
- inventory 使用 Ansible 变量引用：`ansible_user={{ deploy_user.name }}`。
- 角色默认值保留 `deploy`（兼容）。

## 宪章检查（复核）

通过。
