<!--
Sync Impact Report
- 版本变更：无（模板占位） → 1.0.0
- 修改的原则：
  - PRINCIPLE_1 占位 → I. 二进制部署与环境通用性（不可协商）
  - PRINCIPLE_2 占位 → II. Ansible Role 模块化与幂等性
  - PRINCIPLE_3 占位 → III. 测试优先（TDD，不可协商）
  - PRINCIPLE_4 占位 → IV. 集群安全与高可用基线
  - PRINCIPLE_5 占位 → V. 可运维性与可扩展性
- 新增章节：
  - 技术与部署约束（替换 SECTION_2 占位）
  - 开发与交付工作流（替换 SECTION_3 占位）
- 删除章节：
  - 无
- 模板/运行时依赖：
  - ✅ 已应用 .specify/templates/constitution-template.md（通过 resolve_template.py 解析的 zh-cn 预设）
  - ✅ 已审阅 .specify/templates/plan-template.md（Constitution Check 为运行时占位，无需修改）
  - ✅ 已审阅 .specify/templates/spec-template.md（无宪章硬编码引用，无需修改）
  - ✅ 已审阅 .specify/templates/tasks-template.md（测试为可选项，但本宪章原则 III 要求 TDD；后续任务生成需遵循宪章）
- 后续 TODO：无（批准日期按首次正式制定日设为 2026-12-30，如有更早正式采用日期请手动修正）
-->
# k8s 二进制部署 Ansible 项目宪章

## 核心原则

### I. 二进制部署与环境通用性（不可协商）
- 项目 MUST 以二进制形式部署 Kubernetes 集群组件，不得将 kubeadm、系统包管理器
  安装的 Kubernetes 组件作为主要交付路径。
- 项目 MUST 通过配置支持部署用户指定的任意 Kubernetes 版本；版本、下载地址、
  校验和等 MUST 可配置。
- 项目 MUST 支持在任意 Linux 发行版主机上部署；发行版差异逻辑 MUST 通过变量
  或角色条件隔离，不得硬编码单一发行版假设。
- 所有依赖网络的下载（二进制包、镜像、依赖包）MUST 支持可配置的代理设置。

**理由**：通用性是本项目的核心价值。只有将版本与环境差异收敛到配置层，才能在
不同发行版和版本组合下复用同一套部署能力。

### II. Ansible Role 模块化与幂等性
- 项目 MUST 采用 Ansible role 结构组织代码，按职责划分角色（如预检查、
  containerd、二进制安装、控制面、CNI、高可用、节点加入等）。
- 所有 playbook 与 role MUST 幂等：重复执行后收敛到同一目标状态，不得产生破坏性
  副作用。
- 配置 MUST 外置于 inventory/group_vars/host_vars；角色中 MUST NOT 硬编码版本、
  IP、凭据或环境专属路径。

**理由**：清晰的角色边界和幂等性是 Ansible 自动化可维护、可复用、可审计的前提。

### III. 测试优先（TDD，不可协商）
- 必须强制执行 TDD：先编写或定义失败的测试/验证用例，确认失败后再实现，使其通过，
  最后重构。
- 每个 role/playbook 变更 MUST 包含可自动执行的验证（如语法检查、lint、
  Molecule 场景、集成验证），覆盖关键路径与失败路径。
- 未通过验证的变更 MUST NOT 合并；修复缺陷时 MUST 先补充可复现失败的验证。

**理由**：部署脚本的错误成本高。TDD 将风险前移，确保变更可回归、可验证。

### IV. 集群安全与高可用基线
- 控制面 MUST 采用高可用部署，使用 keepalived + haproxy（或等效 VIP 方案）
  提供稳定的 API 入口。
- 容器运行时 MUST 为 containerd；CNI MUST 为 Cilium。
- 常规业务负载 MUST 仅调度到 node（worker）节点；控制面节点 MUST 配置为不可调度
  或具备等效污点约束。
- 项目 MUST 提供 SSH CA 免密访问续签能力与 Kubernetes 证书续签能力；敏感凭据、
  私钥、CA 材料 MUST NOT 提交到仓库。

**理由**：高可用与安全基线决定集群可用性与运维风险，必须作为不可协商的默认约束。

### V. 可运维性与可扩展性
- 项目 MUST 支持通过脚本/playbook 对集群进行版本升级，并提供升级前检查与失败
  诊断指引。
- 项目 MUST 支持以最小步骤向现有集群新增 worker 节点，新增流程 MUST 可重复执行。
- 脚本与 playbook MUST 提供清晰日志、预检查（preflight）和可操作的错误信息。
- 变更 MUST 保持 inventory/配置接口的向后兼容；不兼容变更 MUST 通过 MAJOR 版本
  升级并提供迁移说明。

**理由**：部署不是一次性交付。可升级、可扩容、可诊断才能支撑集群的长期生命周期。

## 技术与部署约束

- **部署方式**：Kubernetes 组件以二进制文件分发与安装；Ansible 作为编排与配置工具。
- **运行时与网络**：CRI 固定为 containerd；CNI 固定为 Cilium。
- **高可用**：控制面通过 keepalived 提供 VIP，通过 haproxy 负载均衡 API Server。
- **节点角色**：master 节点承担控制面职责；业务工作负载仅部署在 node 节点。
- **网络与下载**：支持 HTTP/HTTPS 代理配置；离线/受限网络场景下的地址与镜像源
  MUST 可配置。
- **安全运维**：支持 SSH CA 免密续签与 Kubernetes 证书续签；证书与密钥轮转操作
  MUST 可审计、可回滚或具备明确恢复步骤。
- **兼容性**：目标平台为通用 Linux 发行版；角色 MUST 以能力探测与条件分支处理
  包管理器、服务管理器和系统差异。

## 开发与交付工作流

- **开发模式**：采用 TDD。先定义验证（测试/检查）再实现，遵循 Red-Green-Refactor。
- **代码组织**：按 Ansible role 拆分职责；公共变量与默认值集中管理；避免重复逻辑。
- **变更验证**：提交前 MUST 通过静态检查（如 ansible-lint/yamllint）与相关测试
  场景；涉及集群行为的变更 MUST 提供集成或端到端验证证据。
- **评审门禁**：评审 MUST 检查宪章符合性（通用性、幂等性、TDD、安全基线、可运维性）。
  引入复杂度或偏离原则时 MUST 在评审中说明理由与替代方案。
- **发布与升级**：版本升级、节点扩容、证书续签等运维动作 MUST 具备可执行入口
  （playbook/脚本）与文档说明。

## 治理

- 本宪章优先于本项目其他开发实践与口头约定；冲突时以本宪章为准。
- 修订流程：提出修订说明（动机、影响范围、迁移/兼容方案）→ 评审确认 → 更新本文件
  与同步影响报告 → 更新版本与日期。
- 版本策略：采用语义化版本。
  - MAJOR：删除或重定义原则，导致不向后兼容的治理变更。
  - MINOR：新增原则/章节，或对指导性约束进行实质性扩展。
  - PATCH：措辞澄清、错别字修复、非语义性润色。
- 合规审查：所有设计、评审与实现检查 MUST 验证是否符合本宪章；不符合项 MUST 在
  评审记录中给出明确豁免理由与补偿措施。

**版本**：1.0.0 | **批准日期**：2026-12-30 | **最后修订**：2026-12-30
