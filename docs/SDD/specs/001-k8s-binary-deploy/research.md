# 研究与决策：Kubernetes 二进制部署自动化平台

**日期**：2026-12-30  
**关联规格**：`spec.md`  
**目的**：收敛 Technical Context 中的关键决策，消除规划歧义。

## 决策 1：Ansible 项目组织与执行模型

- **Decision**：采用 `playbooks/` + `roles/` + `inventories/` 结构；每个运维动作提供独立 playbook（`site.yml`、`scale.yml`、`upgrade.yml`、`renew-k8s-certs.yml`、`renew-ssh-ca.yml`）。所有 role 以幂等方式编写。
- **Rationale**：与宪章“Role 模块化与幂等性、可运维入口”一致；入口清晰，便于 TDD 与回归验证。
- **Alternatives considered**：
  - 单一超大 playbook：拒绝，难维护、难测试、难局部重试。
  - 纯 shell 脚本：拒绝，跨发行版与幂等控制成本高，不符合 Ansible 要求。

## 决策 2：支持矩阵与系统基线

- **Decision**：首版声明兼容矩阵覆盖主流 `systemd` 发行版：RHEL 系列（Rocky Linux 8/9、AlmaLinux 8/9、RHEL 8/9）与 Debian/Ubuntu 系列（Debian 11/12、Ubuntu 20.04/22.04/24.04）。未列入矩阵允许尝试但不纳入首版验收承诺。
- **Rationale**：落实澄清结果，兼顾“通用性”与可验证边界；`systemd` 是二进制组件服务管理的共同基线。
- **Alternatives considered**：
  - 承诺“任意发行版”并作为验收目标：拒绝，测试不可控。
  - 仅支持 RHEL 系列：拒绝，覆盖面不足。

## 决策 3：二进制获取、校验与代理

- **Decision**：所有二进制/制品（Kubernetes、etcd、containerd、runc、CNI 插件、cilium-cli 等）通过变量配置下载 URL 与 `sha256` 校验和；下载任务统一支持 `http_proxy/https_proxy/no_proxy`（可为空）。制品缓存到控制端/目标端可配置目录，已存在且校验通过则跳过下载。
- **Rationale**：满足 FR-002/FR-009/FR-016 与幂等要求；校验和防止供应链/传输损坏。
- **Alternatives considered**：
  - 仅支持直连下载：拒绝，不满足代理需求。
  - 不做校验和：拒绝，安全与可追溯性不足。

## 决策 4：PKI 与证书工具

- **Decision**：使用 `openssl`（发行版常见、无额外依赖）生成集群 PKI 与组件证书；证书布局采用标准 Kubernetes 二进制部署模型（CA、apiserver、etcd、controller-manager、scheduler、kubelet、admin/kubeconfig 等）。K8s 证书续签通过重新生成到期/临期证书并滚动加载相关服务完成。
- **Rationale**：`openssl` 在目标发行版可用性高，便于离线/受限环境；覆盖 FR-012 所要求的全部关键证书。
- **Alternatives considered**：
  - `cfssl`：可行但增加额外二进制依赖；作为可选后续增强，不作为首版默认。
  - 依赖 kubeadm 证书命令：拒绝，违反二进制部署约束。

## 决策 5：etcd 与控制面拓扑

- **Decision**：采用 stacked etcd（etcd 与控制面组件同机部署于 master 节点）作为首版默认拓扑；支持奇数个 master（首版验收基线 3）。etcd 使用二进制与 systemd 管理，证书独立。
- **Rationale**：与 3 master HA 基线匹配，部署复杂度可控；满足高可用与二进制部署约束。
- **Alternatives considered**：
  - 外部独立 etcd 集群：可作为后续扩展，但增加首版范围与变量复杂度。
  - 单节点 etcd：拒绝，不满足 HA 基线。

## 决策 6：控制面高可用入口

- **Decision**：`keepalived` 提供 VIP（VRRP），`haproxy` 在各 master 上监听 VIP/端口并负载均衡到本地/集群 `kube-apiserver` 健康端点。kubelet/kube-proxy/管理 kubeconfig 统一指向 VIP 入口。
- **Rationale**：符合宪章与 FR-007；组件成熟、可观测、易排障。
- **Alternatives considered**：
  - 仅 DNS 轮询：拒绝，故障切换与健康感知不足。
  - kube-vip 等替代方案：可行但本项目约束已指定 keepalived+haproxy。

## 决策 7：容器运行时与 CNI

- **Decision**：CRI 使用 containerd（systemd cgroup），配置镜像/代理相关参数可变量化。CNI 使用 Cilium，按声明版本通过可配置制品（如 cilium-cli + chart/manifests）安装；Cilium 配置项（Pod CIDR、kube-proxy 替换模式等）外置。
- **Rationale**：满足 FR-005/FR-006；containerd+cilium 是稳定组合；配置外置满足通用性。
- **Alternatives considered**：
  - CRI-O / Calico：拒绝，偏离用户/宪章约束。

## 决策 8：升级策略

- **Decision**：仅支持同次版本 patch 升级与逐个 minor 升级（不跳级）。升级顺序：preflight/备份提示 → control-plane（逐节点）→ worker（逐节点/可分批）→ CNI/运行时按兼容矩阵（可选）。升级前校验当前版本、目标版本、集群健康、节点可调度状态。
- **Rationale**：落实澄清结果，控制风险；便于回滚/重试定位。
- **Alternatives considered**：
  - 支持自动跳级：拒绝，兼容性与测试风险高。
  - 仅 patch：拒绝，不满足用户“版本升级”预期。

## 决策 9：SSH CA 用户证书续签模型

- **Decision**：项目管理运维/Ansible 访问所用 SSH 用户证书的签发与续签。CA 私钥/签发能力由运维环境提供（路径或变量注入），仓库不存储私钥。续签流程生成新用户证书、更新目标访问配置并验证登录；支持重复执行。
- **Rationale**：落实澄清结果（FR-013），满足安全与自动化访问需求。
- **Alternatives considered**：
  - 仅管理主机证书：拒绝，不匹配澄清选择。
  - 静态 SSH 密钥长期不轮转：拒绝，安全性不足。

## 决策 10：测试与验证策略（TDD）

- **Decision**：分层验证：
  1. 静态：`yamllint`、`ansible-lint`、`ansible-playbook --syntax-check`（所有入口 playbook）。
  2. 角色级：Molecule 场景（至少覆盖 preflight/download/containerd/ha 关键逻辑）。
  3. 契约/结构：pytest/shell 检查 inventory schema、变量契约、生成文件关键字段。
  4. 集成验收：在声明兼容矩阵环境执行部署/扩容/升级/续签验收脚本并采集证据。
  每个变更先新增/更新失败验证，再实现。
- **Rationale**：满足宪章 TDD 与可运维性；在无法总是依赖真实多机环境时仍有可执行门禁。
- **Alternatives considered**：
  - 仅手工验收：拒绝，不可回归。
  - 仅 lint：拒绝，无法覆盖行为与幂等性。

## 决策 11：敏感信息与产物管理

- **Decision**：`.gitignore` 排除证书私钥、kubeconfig、secrets、制品缓存、Molecule 临时文件。示例 inventory 仅包含占位值；真实凭据通过 Ansible Vault/外部变量文件注入。
- **Rationale**：满足 FR-017 与宪章安全基线。
- **Alternatives considered**：
  - 仓库内明文存储示例密钥：拒绝，高风险。

## 遗留事项

无。所有 `NEEDS CLARIFICATION` 已在本阶段解决。
