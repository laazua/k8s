---

description: "Kubernetes 二进制部署自动化平台任务清单"
---

# 任务：Kubernetes 二进制部署自动化平台

**输入**：来自 `/specs/001-k8s-binary-deploy/` 的设计文档  
**前置条件**：`plan.md`（必需）、`spec.md`（必需）、`research.md`、`data-model.md`、`contracts/`、`quickstart.md`

**测试**：本功能明确要求 TDD（宪章原则 III、`FR-018`）。每个用户故事均包含先行测试任务，必须先编写并确认失败后再实现。

**组织方式**：按用户故事分组，使每个故事都能独立实现和测试。

## 格式：`[ID] [P?] [Story] 描述`

- **[P]**：可并行执行（不同文件，且彼此无依赖）
- **[Story]**：任务所属用户故事（例如 `US1`、`US2`、`US3`、`US4`）
- 描述中包含准确文件路径

## 路径约定

- Ansible 自动化项目结构（见 `plan.md`）：仓库根目录下的 `playbooks/`、`roles/`、`inventories/`、`tests/`、`scripts/`、`docs/`

---

## 阶段 1：初始化（共享基础设施）

**目的**：建立项目骨架、工具链与示例配置。

- [X] T001 按 `plan.md` 创建 Ansible 项目目录结构（`playbooks/`、`roles/`、`inventories/sample/`、`tests/`、`scripts/`、`docs/`）
- [X] T002 [P] 在 `ansible.cfg` 中配置默认 inventory、roles_path、stdout 回调与 SSH/重试基线
- [X] T003 [P] 在 `requirements.yml` 中声明所需 Ansible collections（如 `ansible.posix`、`community.general`）
- [X] T004 [P] 在 `tests/lint/.yamllint.yml` 和 `tests/lint/.ansible-lint` 中配置静态检查规则
- [X] T005 [P] 在 `.gitignore` 中忽略证书私钥、kubeconfig、secrets、制品缓存与 Molecule 临时目录（满足 `FR-017`）
- [X] T006 [P] 在 `scripts/verify.sh` 中创建统一验证入口（yamllint/ansible-lint/syntax-check/molecule/pytest）
- [X] T007 [P] 在 `docs/support-matrix.md` 中初始化首版 OS/Kubernetes 兼容矩阵模板（对应 `data-model.md`：`ClusterConfig.os_support_matrix`）

---

## 阶段 2：基础能力（阻塞前置条件）

**目的**：完成所有用户故事共享的前置能力；本阶段完成前不得开始用户故事实现。

**⚠️ 关键要求**：先写测试并确认失败，再实现。

- [X] T008 在 `tests/integration/test_inventory_schema.py` 中编写 inventory/变量契约失败测试（覆盖 `contracts/inventory-schema.md`；校验 `data-model.md`：`ClusterConfig.kubernetes_version`、`ClusterConfig.etcd_version`、`ClusterConfig.containerd_version`、`ClusterConfig.cilium_version`、`ClusterConfig.pod_cidr`、`ClusterConfig.service_cidr`、`ClusterConfig.artifact_checksums`）
- [X] T009 [P] 在 `tests/integration/test_preflight_checks.py` 中编写 preflight 校验失败测试（覆盖 `data-model.md`：`ClusterConfig.os_support_matrix`、`NodeInventory.hostname`、`NodeInventory.ansible_host`、`NodeInventory.role`、`ControlPlaneEndpoint.vip`、`ControlPlaneEndpoint.port`）
- [X] T010 [P] 在 `tests/integration/test_proxy_config.py` 中编写代理配置渲染/传递失败测试（覆盖 `data-model.md`：`ClusterConfig.proxy.http_proxy`、`ClusterConfig.proxy.https_proxy`、`ClusterConfig.proxy.no_proxy`）
- [X] T011 [P] 在 `roles/preflight/molecule/default/molecule.yml` 与 `roles/preflight/molecule/default/verify.yml` 中创建 preflight 角色 Molecule 场景（先失败）
- [X] T012 [P] 在 `roles/download/molecule/default/molecule.yml` 与 `roles/download/molecule/default/verify.yml` 中创建 download 角色 Molecule 场景（先失败）
- [X] T013 在 `inventories/sample/hosts.ini` 中创建示例节点清单（masters/nodes 分组），字段对齐 `data-model.md`：`NodeInventory.hostname`、`NodeInventory.ansible_host`、`NodeInventory.role`、`NodeInventory.ssh_user`、`NodeInventory.ssh_port`
- [X] T014 [P] 在 `inventories/sample/group_vars/all.yml` 中创建全局配置基线（版本、CIDR、VIP、代理、校验和占位），字段对齐 `data-model.md`：`ClusterConfig.kubernetes_version`、`ClusterConfig.etcd_version`、`ClusterConfig.containerd_version`、`ClusterConfig.cilium_version`、`ClusterConfig.pod_cidr`、`ClusterConfig.service_cidr`、`ClusterConfig.control_plane_endpoint`、`ClusterConfig.proxy`、`ClusterConfig.artifact_checksums`、`ClusterConfig.taint_control_plane`
- [X] T015 [P] 在 `inventories/sample/group_vars/masters.yml` 与 `inventories/sample/group_vars/nodes.yml` 中创建分组默认值
- [X] T016 在 `roles/preflight/tasks/main.yml` 中实现前置检查（OS 矩阵、主机名唯一性、连通性、端口/资源、版本格式、VIP/端口冲突），落实 `data-model.md`：`ClusterConfig.os_support_matrix`、`NodeInventory.hostname`、`NodeInventory.ansible_host`、`NodeInventory.role`、`ControlPlaneEndpoint.vip`、`ControlPlaneEndpoint.port`
- [X] T017 [P] 在 `roles/prepare/tasks/main.yml` 中实现系统准备（基础包、内核模块、sysctl、目录、时间同步前置）并保持幂等
- [X] T018 [P] 在 `roles/download/tasks/main.yml` 中实现制品下载/缓存/sha256 校验与代理透传（满足 `FR-009`），落实 `data-model.md`：`ClusterConfig.artifact_checksums`、`ClusterConfig.proxy.http_proxy`、`ClusterConfig.proxy.https_proxy`、`ClusterConfig.proxy.no_proxy`
- [X] T019 在 `roles/download/defaults/main.yml` 与 `roles/preflight/defaults/main.yml` 中定义默认变量与校验入口（含最小 HA 节点数检查）
- [X] T020 在 `scripts/verify.sh` 中接入实际 lint/syntax/pytest 命令并在 `docs/support-matrix.md` 中记录首版支持矩阵（RHEL 8/9、Debian 11/12、Ubuntu 20.04/22.04/24.04）

**检查点**：基础能力就绪；T008-T012 对应测试可执行且 T016-T018 实现后通过。

---

## 阶段 3：用户故事 1 - 部署可用的高可用集群（优先级：P1）🎯 MVP

**目标**：在全新主机上完成二进制部署，产出可用的 HA Kubernetes 集群（containerd + Cilium，业务负载仅在 worker）。

**独立测试**：使用 `inventories/sample` 派生的测试清单执行 `playbooks/site.yml`；验证节点 Ready、VIP 可访问、master 不可调度业务负载；重复执行验证幂等。

### 用户故事 1 的测试（先写并确认失败）⚠️

- [X] T021 [P] [US1] 在 `tests/integration/test_site_playbook_contract.py` 中编写 `playbooks/site.yml` 契约测试（覆盖 `contracts/playbook-contract.md` 的部署入口与成功/失败判据）
- [X] T022 [P] [US1] 在 `tests/integration/test_ha_endpoint_contract.py` 中编写控制面入口契约测试（覆盖 `data-model.md`：`ControlPlaneEndpoint.vip`、`ControlPlaneEndpoint.port`、`ControlPlaneEndpoint.backend_members`、`ControlPlaneEndpoint.health_check_path`）
- [X] T023 [P] [US1] 在 `roles/containerd/molecule/default/verify.yml` 中编写 containerd 角色验证（先失败）
- [X] T024 [P] [US1] 在 `roles/ha/molecule/default/verify.yml` 中编写 keepalived+haproxy 角色验证（先失败）
- [X] T025 [P] [US1] 在 `roles/kubernetes_control_plane/molecule/default/verify.yml` 中编写控制面角色验证（先失败）

### 用户故事 1 的实现

- [X] T026 [P] [US1] 在 `roles/containerd/tasks/main.yml` 与 `roles/containerd/templates/config.toml.j2` 中实现 containerd 安装、systemd 与配置（满足 `FR-005`）
- [X] T027 [P] [US1] 在 `roles/pki/tasks/main.yml` 与 `roles/pki/templates/openssl.cnf.j2` 中实现集群 PKI/组件证书生成与分发（落实 `data-model.md`：`CertificateAsset.name`、`CertificateAsset.type`、`CertificateAsset.scope`、`CertificateAsset.path`、`CertificateAsset.not_after`、`CertificateAsset.owner`、`CertificateAsset.renewable`）
- [X] T028 [P] [US1] 在 `roles/etcd/tasks/main.yml` 与 `roles/etcd/templates/etcd.service.j2` 中实现 etcd 二进制部署与集群启动
- [X] T029 [US1] 在 `roles/ha/tasks/main.yml`、`roles/ha/templates/keepalived.conf.j2`、`roles/ha/templates/haproxy.cfg.j2` 中实现 VIP 与 apiserver 负载均衡（满足 `FR-007`；落实 `data-model.md`：`ControlPlaneEndpoint.vip`、`ControlPlaneEndpoint.port`、`ControlPlaneEndpoint.backend_members`、`ControlPlaneEndpoint.health_check_path`）
- [X] T030 [US1] 在 `roles/kubernetes_control_plane/tasks/main.yml` 与 `roles/kubernetes_control_plane/templates/` 中实现 kube-apiserver/controller-manager/scheduler/kubeconfig 部署（满足 `FR-001`、`FR-004`）
- [X] T031 [US1] 在 `roles/kubernetes_node/tasks/main.yml` 与 `roles/kubernetes_node/templates/` 中实现 kubelet/kube-proxy 部署与节点加入（落实 `data-model.md`：`NodeInventory.role`）
- [X] T032 [US1] 在 `roles/cilium/tasks/main.yml` 与 `roles/cilium/templates/` 中实现 Cilium 安装与配置（满足 `FR-006`）
- [X] T033 [US1] 在 `roles/kubernetes_control_plane/tasks/taint.yml` 中实现 master 不可调度业务负载约束（满足 `FR-008`；落实 `data-model.md`：`ClusterConfig.taint_control_plane`）
- [X] T034 [US1] 在 `playbooks/site.yml` 中编排全量部署流程（preflight→prepare→download→containerd→pki→etcd→control_plane→ha→node→cilium），并输出可定位失败信息（满足 `FR-014`、`FR-015`）
- [X] T035 [US1] 在 `scripts/collect-evidence.sh` 中实现部署验收证据采集（节点状态、Pod 分布、VIP 检查）并记录 `data-model.md`：`OperationRun.action`、`OperationRun.result`、`OperationRun.summary`

**检查点**：US1 可独立部署并验收；重复执行 `site.yml` 收敛。

---

## 阶段 4：用户故事 2 - 扩容 worker 节点（优先级：P2）

**目标**：在不重建集群的前提下新增 worker 节点并可调度。

**独立测试**：向 inventory 新增一个 `node` 主机，执行 `playbooks/scale.yml --limit <new-node>`，验证节点 Ready 且不影响现有节点。

### 用户故事 2 的测试（先写并确认失败）⚠️

- [X] T036 [P] [US2] 在 `tests/integration/test_scale_playbook_contract.py` 中编写 scale 契约测试（覆盖 `contracts/playbook-contract.md` 的扩容入口与幂等要求）
- [X] T037 [P] [US2] 在 `tests/integration/test_inventory_new_node.py` 中编写新增节点清单校验测试（覆盖 `data-model.md`：`NodeInventory.hostname`、`NodeInventory.ansible_host`、`NodeInventory.role`，并验证 role 冲突拒绝）

### 用户故事 2 的实现

- [X] T038 [US2] 在 `playbooks/scale.yml` 中实现仅针对 `role=node` 新增主机的扩容入口（满足 `FR-010`）
- [X] T039 [US2] 在 `roles/kubernetes_node/tasks/join.yml` 中实现 worker 加入/重试/已加入收敛逻辑（满足 `FR-015`）
- [X] T040 [US2] 在 `roles/preflight/tasks/scale.yml` 中补充扩容前检查（节点角色冲突、已存在节点、连通性、必要端口）
- [X] T041 [US2] 在 `docs/operations.md` 中编写新增 worker 节点操作说明与验收命令（引用 `quickstart.md` 第 7 节）

**检查点**：US2 可独立执行并通过契约测试；重复执行不破坏集群。

---

## 阶段 5：用户故事 3 - 集群版本升级（优先级：P3）

**目标**：按受控流程完成 patch 或逐个 minor 升级，并阻断不支持路径。

**独立测试**：在健康集群上设置目标版本执行 `playbooks/upgrade.yml` 验证升级成功；设置跨多个 minor 版本验证被 preflight 阻断。

### 用户故事 3 的测试（先写并确认失败）⚠️

- [X] T042 [P] [US3] 在 `tests/integration/test_upgrade_version_gate.py` 中编写版本门禁失败测试（覆盖 `data-model.md`：`ClusterConfig.kubernetes_version`、`OperationRun.action`、`OperationRun.target_version`、`OperationRun.source_version`、`OperationRun.result`、`OperationRun.failed_step`）
- [X] T043 [P] [US3] 在 `tests/integration/test_upgrade_playbook_contract.py` 中编写升级契约测试（覆盖 `contracts/playbook-contract.md` 升级入口、顺序与阻断规则）

### 用户故事 3 的实现

- [X] T044 [US3] 在 `roles/upgrade/tasks/precheck.yml` 中实现升级前检查（版本支持范围、跳级阻断、集群健康、节点状态），落实 `data-model.md`：`OperationRun.action`、`OperationRun.source_version`、`OperationRun.target_version`、`OperationRun.result`、`OperationRun.failed_step`
- [X] T045 [US3] 在 `roles/upgrade/tasks/control_plane.yml` 中实现 control-plane 逐节点滚动升级
- [X] T046 [US3] 在 `roles/upgrade/tasks/nodes.yml` 中实现 worker 分批升级与节点就绪验证
- [X] T047 [US3] 在 `playbooks/upgrade.yml` 中编排升级流程并输出版本前后对比与失败定位（满足 `FR-011`）
- [X] T048 [US3] 在 `docs/operations.md` 中补充升级操作、支持范围与回滚/重试指引

**检查点**：US3 可独立验证 patch/+1 minor 成功，跨 minor 跳级被阻断。

---

## 阶段 6：用户故事 4 - 证书与访问凭据续签（优先级：P4）

**目标**：在不重建集群的情况下完成 K8s 关键证书续签与 SSH CA 用户证书续签。

**独立测试**：在已部署集群执行 `playbooks/renew-k8s-certs.yml` 与 `playbooks/renew-ssh-ca.yml`，验证证书/凭据更新且访问恢复；重复执行不破坏可用性。

### 用户故事 4 的测试（先写并确认失败）⚠️

- [X] T049 [P] [US4] 在 `tests/integration/test_renew_k8s_certs_contract.py` 中编写 K8s 证书续签契约测试（覆盖 `data-model.md`：`CertificateAsset.type`、`CertificateAsset.scope`、`CertificateAsset.not_after`、`CertificateAsset.renewable`、`OperationRun.action`）
- [X] T050 [P] [US4] 在 `tests/integration/test_renew_ssh_ca_contract.py` 中编写 SSH CA 续签契约测试（覆盖 `data-model.md`：`CertificateAsset.type`、`CertificateAsset.owner`、`CertificateAsset.path`、`CertificateAsset.not_after`、`OperationRun.result`）

### 用户故事 4 的实现

- [X] T051 [US4] 在 `roles/renew_k8s_certs/tasks/main.yml` 中实现 Kubernetes 关键证书续签（控制面、etcd、kubelet 相关、管理 kubeconfig），满足 `FR-012` 并落实 `data-model.md`：`CertificateAsset.name`、`CertificateAsset.type`、`CertificateAsset.not_after`、`CertificateAsset.renewable`
- [X] T052 [US4] 在 `roles/renew_ssh_ca/tasks/main.yml` 中实现 SSH CA 用户证书签发与续签（仅运维/Ansible 访问用户证书），满足 `FR-013` 并落实 `data-model.md`：`CertificateAsset.type`、`CertificateAsset.scope`、`CertificateAsset.owner`、`CertificateAsset.path`
- [X] T053 [US4] 在 `playbooks/renew-k8s-certs.yml` 与 `playbooks/renew-ssh-ca.yml` 中编排续签入口与执行结果记录（落实 `data-model.md`：`OperationRun.run_id`、`OperationRun.action`、`OperationRun.operator`、`OperationRun.started_at`、`OperationRun.ended_at`、`OperationRun.result`、`OperationRun.failed_step`、`OperationRun.summary`）
- [X] T054 [US4] 在 `docs/operations.md` 中补充证书/SSH CA 续签操作、权限要求与故障恢复说明

**检查点**：US4 可独立验证；续签后访问正常，重复执行安全收敛。

---

## 阶段 7：完善与横切关注点

**目的**：完善跨故事一致性、文档与端到端验证。

- [X] T055 [P] 在 `docs/operations.md` 中统一整理部署/扩容/升级/续签的运维入口与参数说明
- [X] T056 [P] 在 `tests/integration/test_idempotency.py` 中补充跨 playbook 幂等性回归测试（site/scale/renew）
- [X] T057 在 `scripts/verify.sh` 中固化 quickstart 对应的本地验证命令顺序（对齐 `quickstart.md`）
- [X] T058 在 `specs/001-k8s-binary-deploy/quickstart.md` 与 `contracts/verification-contract.md` 中回填实际命令/路径偏差（如有）
- [X] T059 运行 `scripts/verify.sh` 并整理验收证据到 `docs/` 或 CI 产物目录（按项目约定）

---

## 依赖关系与执行顺序

### 阶段依赖

- **阶段 1（初始化）**：无依赖，可立即开始。
- **阶段 2（基础能力）**：依赖阶段 1 完成；阻塞所有用户故事。
- **阶段 3（US1）**：依赖阶段 2；是 MVP，建议优先完成。
- **阶段 4（US2）**：依赖 US1 提供的可用集群与 node 加入能力。
- **阶段 5（US3）**：依赖 US1 提供的可用集群基线；可与 US2 并行（不同文件为主，但需共享稳定集群环境）。
- **阶段 6（US4）**：依赖 US1 提供的 PKI/访问基线；可与 US2/US3 在代码层并行，集成验收需串行环境。
- **阶段 7（完善）**：依赖计划交付的用户故事完成。

### 用户故事依赖

- **US1（P1）**：基础能力完成后即可开始，无其他故事依赖。
- **US2（P2）**：依赖 US1 的集群部署与节点角色约定，可独立验收扩容能力。
- **US3（P3）**：依赖 US1 的集群基线，可独立验收升级能力。
- **US4（P4）**：依赖 US1 的证书/SSH 基线，可独立验收续签能力。

### 每个用户故事内部顺序

- 先编写测试并确认失败（TDD 红灯）。
- 模型/变量契约与模板先行，再实现 role 任务。
- 先完成 role，再编排 playbook 入口。
- 故事验收通过后再进入下一优先级。

### 并行机会

- 阶段 1 中 T002-T007 可并行。
- 阶段 2 中 T009-T012、T014-T015、T017-T018 可并行。
- US1 中 T021-T025 可并行；T026-T028 可并行。
- US2/US3/US4 的测试任务各自可并行；在不同开发者/不同文件上可并行推进。

---

## 并行示例：用户故事 1

```bash
# 并行启动 US1 的测试任务：
Task: "T021 [US1] 在 tests/integration/test_site_playbook_contract.py 中编写契约测试"
Task: "T022 [US1] 在 tests/integration/test_ha_endpoint_contract.py 中编写控制面入口契约测试"
Task: "T023 [US1] 在 roles/containerd/molecule/default/verify.yml 中编写 containerd 验证"

# 并行启动 US1 的独立 role 实现：
Task: "T026 [US1] 在 roles/containerd/tasks/main.yml 实现 containerd"
Task: "T027 [US1] 在 roles/pki/tasks/main.yml 实现 PKI"
Task: "T028 [US1] 在 roles/etcd/tasks/main.yml 实现 etcd"
```

## 并行示例：用户故事 2

```bash
Task: "T036 [US2] 在 tests/integration/test_scale_playbook_contract.py 中编写 scale 契约测试"
Task: "T037 [US2] 在 tests/integration/test_inventory_new_node.py 中编写新增节点清单校验测试"
```

## 并行示例：用户故事 3

```bash
Task: "T042 [US3] 在 tests/integration/test_upgrade_version_gate.py 中编写版本门禁测试"
Task: "T043 [US3] 在 tests/integration/test_upgrade_playbook_contract.py 中编写升级契约测试"
```

## 并行示例：用户故事 4

```bash
Task: "T049 [US4] 在 tests/integration/test_renew_k8s_certs_contract.py 中编写 K8s 证书续签契约测试"
Task: "T050 [US4] 在 tests/integration/test_renew_ssh_ca_contract.py 中编写 SSH CA 续签契约测试"
```

---

## 实施策略

### MVP 优先（仅用户故事 1）

1. 完成阶段 1：初始化。
2. 完成阶段 2：基础能力（关键阻塞）。
3. 完成阶段 3：US1 部署可用 HA 集群。
4. **暂停并验证**：按 `quickstart.md` 验证部署、幂等、master 不调度业务。
5. 就绪后再演示/交付。

### 增量交付

1. 初始化 + 基础能力 → 基础就绪。
2. 交付 US1 → 可部署集群（MVP）。
3. 交付 US2 → 可扩容 worker。
4. 交付 US3 → 可控升级。
5. 交付 US4 → 可续签证书与 SSH CA。
6. 每个故事完成后独立验证，不破坏前序能力。

### 并行团队策略

1. 团队共同完成阶段 1-2。
2. 阶段 2 完成后：
   - 开发者 A：US1（优先）
   - US1 稳定后，开发者 B：US2，开发者 C：US3，开发者 D：US4
3. 各故事通过各自独立测试后集成。

---

## 备注

- 所有任务均遵循 `- [ ] Txxx [P?] [US?] 描述 + 文件路径` 格式。
- `[US1]`~`[US4]` 映射 `spec.md` 中的 4 个用户故事。
- TDD 为强制要求：每个故事先有失败测试，再实现。
- 受限字段引用以 `data-model.md` 的 `Entity.field` 为准；任务中的实现不得与其冲突。
- 建议每完成一个任务或一组紧密相关任务后提交一次。
