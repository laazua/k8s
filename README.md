# k8s 二进制部署 Ansible 项目

本项目用于以**二进制方式**部署 Kubernetes 集群，基于 Ansible role 组织，支持通用配置、控制面高可用（keepalived + haproxy）、worker 扩容、集群升级、Kubernetes 证书续签与 SSH CA 用户证书续签。

## 关键能力

- 二进制部署 Kubernetes 核心组件（不使用 kubeadm 作为主要交付路径）
- 容器运行时：`containerd`；CNI：`Cilium`
- 控制面高可用：`keepalived`（VIP）+ `haproxy`（API Server 负载均衡）
- 业务负载仅调度到 worker 节点（master 默认不可调度）
- 支持通过配置指定 Kubernetes 版本、下载地址/校验和、代理
- 支持新增 worker 节点、集群升级、K8s 证书续签、SSH CA 用户证书续签
- 两阶段访问模型：`root` 仅一次性引导；后续部署/运维使用具备免密 sudo 的普通部署用户
- 本地验证入口：`scripts/verify.sh`

## 项目结构

```text
.
├── ansible.cfg
├── requirements.yml
├── inventories/
│   └── sample/
│       ├── hosts.ini
│       └── group_vars/
├── playbooks/
│   ├── bootstrap.yml            # root 一次性引导普通部署用户
│   ├── site.yml                 # 全量部署
│   ├── scale.yml                # 新增 worker
│   ├── upgrade.yml              # 集群升级
│   ├── renew-k8s-certs.yml      # K8s 证书续签
│   └── renew-ssh-ca.yml         # SSH CA 用户证书续签
├── roles/                       # Ansible roles
├── scripts/
│   ├── verify.sh
│   └── collect-evidence.sh
├── docs/
│   ├── operations.md
│   ├── support-matrix.md
│   └── verification-evidence.md
└── tests/
```

## 前置条件

### 控制端

- Linux/macOS
- Python 3.10+
- Ansible（本环境示例：`/home/zhangsan/ansible/bin/ansible-playbook`，需设置 `PYTHONPATH=/home/zhangsan/ansible`）
- `yamllint`、`pytest`（用于本地验证）

### 目标主机

- 主流 `systemd` Linux 发行版（见 `docs/support-matrix.md`）
- SSH 可达，具备 sudo/root 权限
- 主机间网络互通，时间同步正常
- 满足 Kubernetes 运行基础要求（CPU/内存/磁盘/端口）

### 执行身份与安全基线

- **root 仅用于一次性引导**（创建普通部署用户、配置免密 sudo、安装 SSH 信任/CA 公钥）。
- 引导完成后，**部署/扩容/升级/续签统一使用普通部署用户**（由 `deploy_user.name` 配置，默认 `deploy`，`ansible_become: true`，免密 sudo）。
- 不要将明文密码、私钥、kubeconfig、token、CA 私钥提交到仓库；如需密码仅作为过渡方式，优先使用 `ansible-vault` 或 `-k/-K`。

### 高可用基线

- 首版验收建议：3 个 master + 至少 1 个 worker
- 规划一个未占用的控制面 VIP（`control_plane_vip`）

## 最少配置清单（只改 2 个文件）

> 用户只需修改以下 2 个文件；**不建议修改** `roles/*/defaults/main.yml`（角色默认值）。

1. `inventories/<env>/hosts.ini`：填写 master/node 的 `ansible_host`，确认 `ansible_user={{ deploy_user.name }}`
2. `inventories/<env>/group_vars/all.yml`：仅填写“必填（必须修改）”区块
   - `control_plane_vip` / `control_plane_port`
   - `kubernetes_version` 及配套组件版本
   - `deploy_user.name`（默认 `deploy`，按需修改）
   - 制品校验：
     - `artifact_checksum_mode: auto`（默认）无需手填 sha256，自动计算并生成 manifest
     - `artifact_checksum_mode: strict`（离线/锁定）需预置完整 `artifact_checksums.*`（真实 `sha256:...`）
   - 可选项（CIDR/代理/路径/OS 矩阵等）保持默认即可，无需修改

## 快速开始

### 1. 准备 inventory

复制示例配置并按环境修改：

```bash
cp -r inventories/sample inventories/mycluster
```

编辑 `inventories/mycluster/hosts.ini`（`ansible_user` 需与 `group_vars/all.yml` 中 `deploy_user.name` 一致，默认 `deploy`）：

```ini
[masters]
master-1 ansible_host=10.0.0.11 ansible_user={{ deploy_user.name }}
master-2 ansible_host=10.0.0.12 ansible_user={{ deploy_user.name }}
master-3 ansible_host=10.0.0.13 ansible_user={{ deploy_user.name }}

[nodes]
node-1 ansible_host=10.0.0.21 ansible_user={{ deploy_user.name }}
```

### 2. 配置 group_vars

编辑 `inventories/mycluster/group_vars/all.yml`，至少确认以下字段：

- 版本：`kubernetes_version`、`etcd_version`、`containerd_version`、`cilium_version`
- 网络：`pod_cidr`、`service_cidr`、`control_plane_vip`、`control_plane_port`
- 代理（可选）：`artifact_download_proxy.http_proxy/https_proxy/no_proxy`
- 制品校验：`artifact_checksum_mode`（`auto` 默认自动计算；`strict` 需预置 `artifact_checksums`）
- OS 矩阵：`os_support_matrix`
- 部署用户：`bootstrap_user`、`deploy_user`（`deploy_user.name`、`deploy_user.sudo_nopasswd: true`）

### 3. 本地验证

```bash
make verify
# 或：bash scripts/verify.sh
```

说明：脚本会执行 `yamllint`、`ansible-playbook --syntax-check`（若可用）和 `pytest`；`ansible-lint` 未安装时会明确 `SKIP`。

## 阶段 A：root 一次性引导（仅初始化）

> 仅在目标主机尚未准备好普通部署用户时执行。完成后切换到普通部署用户。

1. 准备初始 root 访问（可临时使用 `-k/-K` 或 Vault，不入库）。
2. 执行引导（创建普通部署用户、配置免密 sudo、安装 SSH 信任）：

```bash
make bootstrap INVENTORY=inventories/mycluster/hosts.ini EXTRA_ARGS='-u root -k'
# 或：ansible-playbook -i inventories/mycluster/hosts.ini playbooks/bootstrap.yml -u root -k
```

3. 确认普通部署用户可登录并可免密 sudo。

## 阶段 B：为普通部署用户签发 SSH CA 证书（部署前）

在执行部署前，为普通部署用户签发/配置 SSH CA 用户证书，使 Ansible 可免密访问目标节点。

1. 准备 CA 材料（CA 私钥由运维环境安全提供，不入库）。
2. 执行 SSH CA 用户证书签发/续签：

```bash
make renew-ssh-ca INVENTORY=inventories/mycluster/hosts.ini SSH_CA_KEY_PATH=/secure/ssh_ca
# 或：ansible-playbook -i inventories/mycluster/hosts.ini playbooks/renew-ssh-ca.yml -e ssh_ca_key_path=/secure/ssh_ca
```

3. 验证控制端可使用普通部署用户免密 SSH 到目标主机后，再继续部署。

> 若环境已有合规的免密访问方式，可复用；但需确保 Ansible 对 `hosts.ini` 中目标节点可无交互登录，且该用户具备免密 sudo。

### （可选）自动生成制品校验 manifest

默认 `artifact_checksum_mode: auto` 时，部署下载阶段会自动计算 sha256 并生成 manifest（无需手工回填）。如需提前生成/锁定：

```bash
make fetch-checksums INVENTORY=inventories/mycluster/hosts.ini
# manifest 默认输出到目标机 {{ artifact_cache_dir }}/checksums-manifest.yml
```

## 部署集群（使用普通部署用户）

```bash
make deploy INVENTORY=inventories/mycluster/hosts.ini
# 或：ansible-playbook -i inventories/mycluster/hosts.ini playbooks/site.yml
```

部署完成后验收：

```bash
kubectl --kubeconfig <生成的kubeconfig> get nodes -o wide
kubectl --kubeconfig <生成的kubeconfig> get pods -A
```

预期结果：
- master/node 节点状态为 `Ready`
- 控制面 VIP 可访问 API Server
- 常规业务 Pod 不调度到 master 节点

## 扩容 worker 节点（普通部署用户）

1. 在 `inventories/mycluster/hosts.ini` 的 `[nodes]` 组新增节点（`ansible_user={{ deploy_user.name }}`，与 `deploy_user.name` 一致）。
2. 执行：

```bash
make scale INVENTORY=inventories/mycluster/hosts.ini LIMIT=<new-node>
# 或：ansible-playbook -i inventories/mycluster/hosts.ini playbooks/scale.yml --limit <new-node>
```

3. 验证新节点 `Ready`。

## 集群升级（普通部署用户）

支持范围：**仅同次版本 patch 或逐个 minor 升级**；不支持跨多个 minor 跳级。

```bash
make upgrade INVENTORY=inventories/mycluster/hosts.ini TARGET_VERSION=1.30.3
# 或：ansible-playbook -i inventories/mycluster/hosts.ini playbooks/upgrade.yml -e target_kubernetes_version=1.30.3
```

升级前建议确保集群健康；若目标版本不在支持范围内，precheck 会阻断并给出原因。

## 证书续签（普通部署用户）

### Kubernetes 证书续签

```bash
make renew-k8s-certs INVENTORY=inventories/mycluster/hosts.ini
# 或：ansible-playbook -i inventories/mycluster/hosts.ini playbooks/renew-k8s-certs.yml
```

覆盖范围：维持集群通信所需的关键证书（控制面组件、etcd、节点 kubelet 相关证书及管理 kubeconfig）。

### SSH CA 用户证书续签

```bash
make renew-ssh-ca INVENTORY=inventories/mycluster/hosts.ini SSH_CA_KEY_PATH=/secure/ssh_ca
# 或：ansible-playbook -i inventories/mycluster/hosts.ini playbooks/renew-ssh-ca.yml -e ssh_ca_key_path=/secure/ssh_ca
```

说明：为普通部署用户签发/续签 SSH 用户证书；CA 私钥由运维环境安全提供，不入库。

## 验证与证据

- 本地验证：`bash scripts/verify.sh`
- 证据采集脚本：`scripts/collect-evidence.sh`
- 本地验证记录：`docs/verification-evidence.md`
- 运维细节：`docs/operations.md`

## 支持矩阵与限制

- OS 兼容矩阵见 `docs/support-matrix.md`（首版覆盖 RHEL 系列与 Debian/Ubuntu 系列）。
- 升级限制：不支持跨多个 minor 跳级。
- 未列入兼容矩阵的发行版允许尝试，但不纳入首版验收承诺。

## 安全注意事项

- 不要提交 `*.key`、`*.pem`、kubeconfig、vault 密码、SSH CA 私钥等敏感文件（仓库 `.gitignore` 已默认忽略常见类型）。
- `root` 仅用于一次性引导；日常部署/运维使用普通部署用户 + 免密 sudo。
- 代理、仓库镜像、证书材料等敏感配置建议通过外部变量或 Ansible Vault 注入。

## 故障排查

- **工具缺失**：确认 `python3`、`yamllint`、`pytest`、`ansible-playbook` 可用；本机 Ansible 可用时设置 `PYTHONPATH=/home/zhangsan/ansible`。
- **语法检查失败**：先运行 `bash scripts/verify.sh` 查看具体 playbook/测试报错。
- **连接失败**：检查 `inventories/<env>/hosts.ini` 的 `ansible_host`/`ansible_user`、SSH 连通性与 sudo 权限；引导阶段可用 `-u root -k`。
- **版本不支持/跳级升级**：检查 `kubernetes_version` 与升级目标是否满足“patch 或逐个 minor”规则。
- **下载失败**：检查 `artifact_download_proxy` 与 `no_proxy` 配置，以及制品 URL/sha256。

更多运维操作见 `docs/operations.md`。
