# 实施计划：使用普通用户完成 SSH CA 免密与集群部署

**分支**：`004-nonroot-sudo-deploy` | **日期**：2026-12-30 | **规格**：[spec.md](./spec.md)
**输入**：来自 `/specs/004-nonroot-sudo-deploy/spec.md` 的功能规格

## 摘要

将当前“root 登录示例 inventory”调整为“两阶段”流程：root 仅用于一次性引导（创建普通部署用户、配置免密 sudo、安装 SSH 信任/CA 公钥）；引导后为普通部署用户签发 SSH CA 用户证书，并使用该普通用户执行 site/scale/upgrade/renew 全流程。交付物包括 inventory 示例、引导 playbook/role、SSH CA 相关变量与 README 更新。

## 技术背景

**语言 / 版本**：YAML（Ansible）、Jinja2、Markdown  
**主要依赖**：现有 Ansible roles/playbooks、`ssh-keygen`、Linux sudoers  
**存储**：inventory/group_vars 文件、受控主机上的用户/证书文件  
**测试**：`bash scripts/verify.sh`（yamllint、ansible-playbook --syntax-check、pytest）  
**目标平台**：Linux 目标主机（systemd 发行版），Ansible 控制端  
**项目类型**：Ansible 自动化项目  
**性能目标**：N/A（运维流程变更）  
**约束**：root 仅一次性引导；普通用户需免密 sudo；敏感信息不入库；流程幂等  
**规模 / 范围**：sample inventory、`roles/prepare`/新引导 role、`playbooks/bootstrap.yml`（新增）、README

## 宪章检查

| 原则 | 结论 | 说明 |
|------|------|------|
| I. 二进制部署与环境通用性 | 通过 | 不影响二进制部署；仅调整执行身份 |
| II. Ansible Role 模块化与幂等性 | 通过 | 引导逻辑放入独立 role/playbook，保持幂等 |
| III. 测试优先（TDD） | 通过 | 先补契约/结构测试再改实现 |
| IV. 集群安全与高可用基线 | 通过 | 降低 root 直接使用面；CA 材料不入库 |
| V. 可运维性与可扩展性 | 通过 | 后续 scale/upgrade/renew 统一使用部署用户 |

## 项目结构

### 文档（本功能）

```text
specs/004-nonroot-sudo-deploy/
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
inventories/sample/group_vars/all.yml
playbooks/bootstrap.yml          # 新增：root 一次性引导
roles/bootstrap_user/            # 新增：创建部署用户/免密 sudo/SSH 信任
roles/renew_ssh_ca/              # 调整：面向部署用户签发
README.md                        # 调整流程说明
tests/integration/               # 补充契约测试
```

**结构决策**：新增独立 bootstrap 入口，不把引导逻辑塞进 site.yml；保持现有运维 playbook 不变，仅切换 inventory 用户。

## Phase 0：研究与决策

- 决策：两阶段模型（bootstrap by root → deploy by normal user）。
- 决策：部署用户默认 `deploy`（可配置），sudoers 使用 `NOPASSWD:ALL`（可配置）。
- 决策：SSH CA 信任通过受管主机 `TrustedUserCAKeys` 或 authorized principals 配置（按最小改动）。

## Phase 1：设计与契约

- data-model：定义 DeployUser、BootstrapConfig、AccessCredential。
- contracts：定义 bootstrap playbook 与 inventory 切换契约。
- quickstart：验证引导、签发、切换用户后部署。

## 宪章检查（Phase 1 后复核）

通过，无违反项。
