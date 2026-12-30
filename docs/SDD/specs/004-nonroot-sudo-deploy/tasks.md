---

description: "使用普通用户完成 SSH CA 免密与集群部署任务清单"
---

# 任务：使用普通用户完成 SSH CA 免密与集群部署

**输入**：来自 `/specs/004-nonroot-sudo-deploy/` 的设计文档  
**前置条件**：`plan.md`（必需）、`spec.md`（必需）、`research.md`、`data-model.md`、`contracts/`

**测试**：按宪章 TDD 要求，先补失败测试/契约检查，再实现。

**组织方式**：按用户故事分组。

## 格式：`[ID] [P?] [Story] 描述`

## 阶段 1：初始化（共享准备）

**目的**：确认现有入口与变更范围。

- [X] T001 梳理现有 `inventories/sample/hosts.ini`、`inventories/sample/group_vars/all.yml`、`playbooks/renew-ssh-ca.yml`、`roles/renew_ssh_ca/` 与 `README.md` 的现状
- [X] T002 [P] 在 `tests/integration/test_bootstrap_contract.py` 中创建引导契约测试骨架（覆盖 `contracts/bootstrap-contract.md`）

---

## 阶段 2：基础能力（阻塞前置条件）

**目的**：建立 bootstrap 入口与变量契约。

- [X] T003 在 `tests/integration/test_bootstrap_contract.py` 中编写失败测试：校验 `playbooks/bootstrap.yml` 存在且包含 `bootstrap_user` 角色/任务
- [X] T004 [P] 在 `tests/integration/test_inventory_nonroot_contract.py` 中编写失败测试：校验示例配置包含普通部署用户与 `ansible_become` 设置（覆盖 `data-model.md`：`DeployUser.name`、`DeployUser.sudo_nopasswd`）
- [X] T005 在 `inventories/sample/group_vars/all.yml` 中新增部署用户/引导变量基线（覆盖 `data-model.md`：`BootstrapConfig.bootstrap_user`、`BootstrapConfig.deploy_user`、`DeployUser.name`、`DeployUser.sudo_nopasswd`）

**检查点**：bootstrap 变量与测试基线就绪。

---

## 阶段 3：用户故事 1 - 以普通用户完成免密部署（优先级：P1）🎯 MVP

**目标**：root 一次性引导普通用户+免密 sudo+SSH 信任；后续用普通用户部署。

**独立测试**：`playbooks/bootstrap.yml` 语法/契约通过；README 与示例 inventory 明确两阶段流程；`scripts/verify.sh` 通过。

### 用户故事 1 的测试（先写并确认失败）⚠️

- [X] T006 [P] [US1] 在 `tests/integration/test_bootstrap_role.py` 中编写失败测试：校验 `roles/bootstrap_user/tasks/main.yml` 创建用户并配置 sudoers（覆盖 `data-model.md`：`DeployUser.name`、`DeployUser.groups`、`DeployUser.sudo_nopasswd`）
- [X] T007 [P] [US1] 在 `tests/integration/test_sshca_user_contract.py` 中编写失败测试：校验 `roles/renew_ssh_ca/tasks/main.yml` 面向部署用户证书（覆盖 `data-model.md`：`AccessCredential.user`、`AccessCredential.cert_path`、`AccessCredential.principal`、`AccessCredential.valid_until`）

### 用户故事 1 的实现

- [X] T008 [P] [US1] 在 `roles/bootstrap_user/defaults/main.yml` 与 `roles/bootstrap_user/tasks/main.yml` 中实现一次性引导（创建普通用户、配置免密 sudo、安装 SSH 信任），落实 `data-model.md`：`DeployUser.name`、`DeployUser.uid`、`DeployUser.groups`、`DeployUser.sudo_nopasswd`、`DeployUser.ssh_authorized_keys`
- [X] T009 [US1] 在 `playbooks/bootstrap.yml` 中编排 root 一次性引导入口（使用 `BootstrapConfig.bootstrap_user`）
- [X] T010 [US1] 在 `roles/renew_ssh_ca/defaults/main.yml` 与 `roles/renew_ssh_ca/tasks/main.yml` 中调整 SSH CA 签发目标为普通部署用户，落实 `data-model.md`：`AccessCredential.user`、`AccessCredential.cert_path`、`AccessCredential.principal`、`AccessCredential.valid_until`
- [X] T011 [US1] 在 `inventories/sample/hosts.ini` 与 `inventories/sample/group_vars/all.yml` 中更新示例：root 仅引导、部署用户用于后续执行（落实 `data-model.md`：`BootstrapConfig.bootstrap_user`、`BootstrapConfig.deploy_user`）
- [X] T012 [US1] 在 `README.md` 中更新流程：先 bootstrap（root 一次性）→ 签发普通用户 SSH CA 证书 → 切换普通用户部署集群

**检查点**：US1 文档与入口可独立验证。

---

## 阶段 4：用户故事 2 - 保持运维流程一致（优先级：P2）

**目标**：扩容/升级/续签统一使用普通部署用户。

**独立测试**：README 与 playbook 说明中无后续运维需切回 root 的步骤。

### 用户故事 2 的实现

- [X] T013 [US2] 在 `README.md` 与 `docs/operations.md` 中统一后续运维身份说明（scale/upgrade/renew 均使用普通部署用户）
- [X] T014 [P] [US2] 在 `tests/integration/test_bootstrap_contract.py` 中补充断言：README/契约包含“root 仅一次性引导”与普通用户后续运维说明

**检查点**：US2 文档与契约一致。

---

## 阶段 5：完善与横切关注点

- [X] T015 [P] 更新 `specs/002-update-usage-docs/quickstart.md` 或相关文档引用（如受影响）
- [X] T016 运行 `bash scripts/verify.sh` 并更新必要文档

---

## 依赖关系与执行顺序

- 阶段 1 → 阶段 2 → US1 → US2 → 阶段 5。
- US1 为 MVP；US2 依赖 US1 的用户/流程定义。

## 并行示例：用户故事 1

```bash
Task: "T006 [US1] 在 tests/integration/test_bootstrap_role.py 编写失败测试"
Task: "T007 [US1] 在 tests/integration/test_sshca_user_contract.py 编写失败测试"
Task: "T008 [US1] 在 roles/bootstrap_user/ 中实现引导 role"
```

## 实施策略

### MVP 优先
1. 完成 T001-T005。
2. 完成 T006-T012（US1）。
3. 验证 `scripts/verify.sh` 与文档流程。

### 增量交付
1. US1：两阶段引导+普通用户部署。
2. US2：运维流程统一。

## 备注

- 所有任务遵循 checklist 格式。
- 不提交明文敏感信息。

## Phase 6: Convergence

- [X] T017 在 `roles/preflight/tasks/main.yml` 中增加普通部署用户免密 sudo 预检查（执行 `sudo -n true` 或等效检查），失败时给出明确原因 per SC-004, 边界情况 (partial)
- [X] T018 在 `roles/bootstrap_user/tasks/main.yml` 中为 sshd 配置增加 `sshd -t` 校验并移除对重启失败的静默忽略（`failed_when: false`），确保配置错误可定位 per SC-004, FR-003 (partial)

## Phase 7: Convergence

- [X] T019 在 `roles/bootstrap_user/tasks/main.yml` 与 `roles/bootstrap_user/handlers/main.yml` 中按 OS 家族选择 sshd 服务名（Debian/Ubuntu 使用 `ssh`，RHEL 系列使用 `sshd`），避免 bootstrap 在支持矩阵内发行版失败 per FR-005, plan: OS 支持矩阵 (partial)
