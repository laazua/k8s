# 实施计划：配置项收敛

**分支**：`006-config-consolidation` | **日期**：2026-12-30 | **规格**：[spec.md](./spec.md)
**输入**：来自 `/specs/006-config-consolidation/spec.md` 的功能规格

## 摘要

将用户侧配置收敛到 2 个入口：`inventories/<env>/hosts.ini`（主机与连接）和 `inventories/<env>/group_vars/all.yml`（集群参数）。在 `all.yml` 中按“必填/可选”分区，补充最少配置清单文档与 preflight 必填项校验；角色默认值保留在 `roles/*/defaults/main.yml`，不要求用户修改。

## 技术背景

**语言 / 版本**：YAML、Markdown、Ansible inventory（INI）  
**主要依赖**：现有 Ansible roles/playbooks  
**存储**：inventory 变量文件  
**测试**：`bash scripts/verify.sh`（yamllint、ansible-playbook --syntax-check、pytest）  
**目标平台**：Linux + Ansible 控制端  
**项目类型**：Ansible 自动化项目  
**约束**：不新增配置系统；不破坏现有变量名；默认值兼容；敏感信息不入库  
**规模 / 范围**：`inventories/sample/group_vars/all.yml`、`inventories/sample/hosts.ini` 注释、`roles/preflight/*`、`README.md`、`docs/operations.md`、测试

## 宪章检查

| 原则 | 结论 | 说明 |
|------|------|------|
| I. 二进制部署与环境通用性 | 通过 | 仅收敛配置入口，不绑定特定发行版 |
| II. Ansible Role 模块化与幂等性 | 通过 | 不改变 role 职责 |
| III. 测试优先（TDD） | 通过 | 先补配置契约/preflight 测试 |
| IV. 集群安全与高可用基线 | 通过 | 必填项校验减少误配；敏感信息不入库 |
| V. 可运维性与可扩展性 | 通过 | 降低配置门槛，保留可选覆盖能力 |

## 项目结构

### 文档（本功能）

```text
specs/006-config-consolidation/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
└── tasks.md
```

### 源代码（仓库根目录）

```text
inventories/sample/hosts.ini
inventories/sample/group_vars/all.yml   # 重组：必填/可选分区
roles/preflight/tasks/main.yml           # 补充必填项/REPLACE_ME 校验
roles/preflight/defaults/main.yml        # 必要默认值（不要求用户改）
README.md                                # 最少配置清单
docs/operations.md                       # 配置入口/优先级说明
tests/integration/                       # 配置契约测试
```

**结构决策**：不引入新配置文件格式；以 `group_vars/all.yml` 为唯一变量入口，角色 defaults 仅作兜底。

## Phase 0：研究与决策

- 决策：用户配置入口固定为 `hosts.ini` + `group_vars/all.yml`。
- 决策：必填项最小集合 = 主机清单（hosts）+ `control_plane_vip` + `kubernetes_version` + `artifact_checksums`（非 REPLACE_ME）+ `deploy_user.name`（已有默认）。
- 决策：可选项保留默认值（CIDR、端口、路径、代理、OS 矩阵、taint 等），用户不改 role defaults。

## Phase 1：设计与契约

- data-model：定义 ConfigEntryPoint、RequiredConfig、OptionalConfig。
- contracts：定义“最少配置清单”与校验行为。
- quickstart：验证只改 2 个文件可通过 preflight/verify。

## 宪章检查（Phase 1 后复核）

通过，无违反项。
