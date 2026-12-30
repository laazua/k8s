# 实施计划：Kubernetes 二进制部署自动化平台

**分支**：`001-k8s-binary-deploy` | **日期**：2026-12-30 | **规格**：[spec.md](./spec.md)
**输入**：来自 `/specs/001-k8s-binary-deploy/spec.md` 的功能规格

## 摘要

交付一套基于 Ansible role 的 Kubernetes 二进制部署项目，覆盖集群首装、高可用控制面、节点扩容、版本升级、Kubernetes 证书续签与 SSH CA 用户证书续签。方案以“配置驱动 + 幂等 role + 前置检查 + 可验证验收”为核心：通过 inventory/group_vars 声明目标版本、节点角色、网络与代理；通过分层 role 完成二进制分发、系统准备、证书/PKI、etcd、控制面、worker 加入、CNI（Cilium）与 HA（keepalived + haproxy）；通过 ansible-lint/yamllint/语法检查/Molecule 与集成验收脚本落实 TDD 与回归门禁。

## 技术背景

**语言 / 版本**：YAML（Ansible Playbook/Role）、Jinja2 模板、Bash（少量辅助脚本）；Ansible Core 2.16+；Python 3.10+（控制端）  
**主要依赖**：Ansible Core、ansible-lint、yamllint、Molecule（含 delegated/默认 driver）、containerd、Cilium、keepalived、haproxy、etcd、Kubernetes 二进制组件（kube-apiserver/kube-controller-manager/kube-scheduler/kubelet/kube-proxy/kubectl）、cfssl 或 openssl（证书工具，见 research.md）  
**存储**：本地文件系统（inventory、group_vars、证书产物目录、制品缓存目录）；不引入数据库  
**测试**：`ansible-lint`、`yamllint`、`ansible-playbook --syntax-check`、Molecule role 场景、pytest/shell 验收脚本（用于契约/清单校验）  
**目标平台**：控制端为 Linux/macOS 管理机；受管节点为主流 `systemd` Linux 发行版（首版兼容矩阵：RHEL 系列 8/9、Debian 11/12、Ubuntu 20.04/22.04/24.04）  
**项目类型**：基础设施自动化（Ansible playbook + roles）  
**性能目标**：满足 `SC-003`（单 master 故障后控制面入口 60 秒内恢复）、`SC-005`（新增 worker 15 分钟内可调度，不含下载时间）；常规部署在目标主机与网络正常时可重复完成  
**约束**：必须二进制部署（非 kubeadm/系统包 Kubernetes）；CRI=containerd；CNI=Cilium；HA=keepalived+haproxy；业务负载仅 worker；支持 HTTP/HTTPS 代理；仅支持同次版本 patch 与逐个 minor 升级；不支持跨多个 minor 跳级；敏感材料不入库；所有流程幂等  
**规模 / 范围**：首版面向中小规模集群（典型 3 control-plane + N worker）；支持单集群生命周期管理（部署/扩容/升级/续签）

## 宪章检查

*门禁：必须在阶段 0 研究开始前通过，并在阶段 1 设计完成后重新检查。*

| 原则 | 门禁要求 | 计划符合性 | 状态 |
|------|----------|------------|------|
| I. 二进制部署与环境通用性 | 二进制交付；版本/下载/校验可配置；发行版差异隔离；代理可配置 | 采用二进制下载+校验+systemd 管理；版本/URL/sha256 全部变量化；OS 差异通过 `os_family`/role vars 隔离；统一代理变量 | 通过 |
| II. Ansible Role 模块化与幂等性 | role 分层；幂等；配置外置 | 按职责拆分 role；任务使用声明式模块与状态判断；inventory/group_vars 承载配置 | 通过 |
| III. 测试优先（TDD） | 先测后实现；自动验证门禁 | 为每个 role 定义 Molecule/语法/lint 验证；变更先补失败用例再实现；CI/本地门禁命令写入 quickstart | 通过 |
| IV. 集群安全与高可用基线 | keepalived+haproxy；containerd；Cilium；master 不调度业务；SSH CA/K8s 证书续签；敏感信息不入库 | HA 入口固定；master taint；证书与 SSH CA 续签独立 playbook/role；secrets 通过外部变量/本地忽略目录 | 通过 |
| V. 可运维性与可扩展性 | 升级/扩容/续签可执行；日志与 preflight；兼容性策略 | 独立 playbook：site/scale/upgrade/renew-*；preflight role 前置；升级前版本/健康检查；失败输出可定位 | 通过 |

**门禁结论（Phase 0 前）**：通过，无违反项。

## 项目结构

### 文档（本功能）

```text
specs/001-k8s-binary-deploy/
├── plan.md              # 本文件
├── research.md          # Phase 0 输出
├── data-model.md        # Phase 1 输出
├── quickstart.md        # Phase 1 输出
├── contracts/           # Phase 1 输出
└── tasks.md             # Phase 2 输出（由 /speckit.tasks 生成，不在本命令创建）
```

### 源代码（仓库根目录）

```text
ansible.cfg
requirements.yml                  # Ansible collection 依赖（如需要）
inventories/
├── sample/
│   ├── hosts.ini                 # 节点清单（master/node 分组）
│   ├── group_vars/
│   │   ├── all.yml               # 全局配置（版本、代理、路径、开关）
│   │   ├── masters.yml
│   │   └── nodes.yml
│   └── host_vars/

playbooks/
├── site.yml                      # 全量部署入口
├── scale.yml                     # 新增 worker 节点
├── upgrade.yml                   # 集群升级
├── renew-k8s-certs.yml           # Kubernetes 证书续签
└── renew-ssh-ca.yml              # SSH CA 用户证书续签

roles/
├── preflight/                    # 前置检查（OS/资源/端口/版本/连通性）
├── prepare/                      # 系统准备（内核参数、模块、依赖包、目录）
├── download/                     # 二进制/制品下载与校验（支持代理）
├── containerd/                   # containerd 安装与配置
├── etcd/                         # etcd 集群部署（控制面）
├── pki/                          # 证书生成/分发/续签
├── kubernetes_control_plane/     # apiserver/controller-manager/scheduler/kubeconfig
├── kubernetes_node/              # kubelet/kube-proxy/节点加入
├── ha/                           # keepalived + haproxy
├── cilium/                       # Cilium CNI 安装
├── upgrade/                      # 版本升级编排（滚动/检查）
├── renew_k8s_certs/              # K8s 证书续签逻辑
└── renew_ssh_ca/                 # SSH CA 用户证书签发/续签逻辑

scripts/
├── verify.sh                     # 本地统一验证入口（lint/syntax/test）
└── collect-evidence.sh           # 验收证据采集（可选）

tests/
├── molecule/                     # role 级 Molecule 场景
├── lint/                         # lint 配置（yamllint/ansible-lint）
└── integration/                  # 集成/验收脚本与清单

docs/
└── support-matrix.md             # 支持矩阵（OS/K8s 版本）
```

**结构决策**：采用单一 Ansible 自动化项目结构（无前后端拆分）。以 `playbooks/` 作为运维入口，以 `roles/` 承载可测试的职责单元，以 `inventories/sample` 作为配置模板。该结构直接满足宪章的 role 模块化、配置外置与可运维入口要求。

## Phase 0：研究与决策（输出：research.md）

已将以下关键决策收敛到 `research.md`，无遗留 `NEEDS CLARIFICATION`：
- 证书工具选择（openssl/cfssl）与 PKI 布局
- 二进制下载/校验与代理策略
- etcd 部署拓扑（stacked on control-plane）
- HA（keepalived VRRP + haproxy）与健康检查
- Cilium 安装方式（cilium-cli/helm chart 二进制化交付策略）
- 升级策略（逐 minor / patch，滚动顺序）
- SSH CA 用户证书签发/续签模型
- 测试策略（lint/syntax/molecule/integration 分层）

## Phase 1：设计与契约（输出：data-model.md、contracts/、quickstart.md）

- `data-model.md`：定义配置、节点、证书资产、执行记录等实体、字段、校验规则与状态转换。
- `contracts/`：定义运维入口契约（playbook 输入/输出约定、inventory 变量契约、验证命令契约）。
- `quickstart.md`：定义可执行的验证路径（静态检查、角色测试、部署/扩容/升级/续签验收步骤与预期结果）。

## 宪章检查（Phase 1 设计后复核）

| 原则 | 复核结果 | 说明 |
|------|----------|------|
| I. 二进制部署与环境通用性 | 通过 | research 明确二进制来源、校验与代理；data-model 约束版本/URL 可配置；无 kubeadm 主路径 |
| II. Ansible Role 模块化与幂等性 | 通过 | contracts 固化 playbook/role 边界与变量契约；quickstart 包含重复执行收敛验证 |
| III. 测试优先（TDD） | 通过 | quickstart 将 lint/syntax/molecule 作为前置门禁；tasks 阶段将按“先失败验证后实现”展开 |
| IV. 集群安全与高可用基线 | 通过 | HA/CRI/CNI/taint/续签均有契约与数据模型约束；敏感目录排除入库 |
| V. 可运维性与可扩展性 | 通过 | scale/upgrade/renew 入口独立；升级前检查与支持范围明确；失败可定位 |

**门禁结论（Phase 1 后）**：通过，无需复杂度豁免。

## 复杂度追踪

无宪章违反项。
