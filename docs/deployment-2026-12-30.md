# Kubernetes 二进制 Ansible 部署实录（2026-12-30）

本文记录本次在 4 台 Rocky Linux 10.1 主机上，使用仓库 Ansible playbook 完成 Kubernetes 二进制集群部署与 node-1 扩容的完整过程。内容包含实际执行命令、遇到的问题、修复方式与验收结果；敏感信息（密码、私钥内容）已脱敏，不写入文档。

## 1. 目标与范围

- 目标：按 `inventories/sample/hosts.ini` 完成 SSH CA 免密配置、3 台 master 集群部署、node-1 扩容，并记录问题与修复。
- 控制端：`192.168.165.86`（用户 `zhangsan`，仓库路径 `/opt/codes/k8s`）
- 目标主机：
  - `master-1` 192.168.165.71
  - `master-2` 192.168.165.72
  - `master-3` 192.168.165.73
  - `node-1`   192.168.165.74
- 部署用户：`zhangsan`（由 `deploy_user.name` 渲染）
- 控制面 VIP：`192.168.165.70:6443`（keepalived + haproxy）
- 组件版本：Kubernetes `1.38.0`、etcd `3.5.13`、containerd `1.7.16`、runc `1.1.12`、Cilium `1.15.5`、cilium-cli `0.16.7`
- 网络/运行时：containerd + Cilium，Pod CIDR `10.244.0.0/16`，Service CIDR `10.96.0.0/12`

## 2. 前置检查

### 2.1 本地工具与代码状态

```bash
cd /opt/codes/k8s
make verify
```

说明：
- 本机 `ansible-playbook` 路径为 `/home/zhangsan/ansible/bin/ansible-playbook`，执行时设置 `PYTHONPATH=/home/zhangsan/ansible`。
- `make verify` 通过：36 个 pytest 契约测试通过，Ansible playbook 语法检查通过。

### 2.2 目标机 SSH 可达性与凭据

初始检查（BatchMode）发现 71-74 均拒绝现有 SSH 密钥/证书：

```bash
ssh -o StrictHostKeyChecking=no -o BatchMode=yes -o ConnectTimeout=5 zhangsan@192.168.165.71 'hostname'
# Permission denied (publickey,gssapi-keyex,gssapi-with-mic,password)
```

root 密码来自控制端 `.env`（仅本地使用，已在 `.gitignore` 中忽略）。使用 `.env` 中同一 `ROOT_PASSWD` 验证：

- `192.168.165.71/72/73`：root 登录成功
- `192.168.165.74`：初次返回 `Permission denied`

对 node-1 再次确认仍使用 `.env` 同一密码后，判断为目标机 sshd/root 登录限制。目标机侧将 `PermitRootLogin` 调整为 `yes` 后，再次使用 `.env` 同一密码验证：

```bash
# 控制端（脱敏示意）：从 .env 读取 ROOT_PASSWD 后执行
sshpass -p "$ROOT_PASSWD" ssh -o StrictHostKeyChecking=no root@192.168.165.74 'id -un; hostnamectl --static'
# root
```

结论：`.env` 中 root 密码对 4 台主机有效；node-1 初次失败原因为目标机 sshd/root 登录限制，不是 `.env` 密码错误。

## 3. SSH CA 免密与引导

### 3.1 复用已有 SSH CA

本次复用控制端已有 CA（私钥不入库）：

```bash
# 控制端
~/.ssh/k8s-ssh-ca      # 私钥
~/.ssh/k8s-ssh-ca.pub  # 公钥（分发给目标机 sshd TrustedUserCAKeys）
```

清单中 SSH CA 配置（`inventories/sample/group_vars/all.yml`）：

```yaml
ssh_ca:
  enabled: true
  ca_pub_path: "~/.ssh/k8s-ssh-ca.pub"
  key_path: "~/.ssh/k8s-ssh-ca"
  validity: "+52w"
```

### 3.2 root 一次性引导（bootstrap）

`playbooks/bootstrap.yml` 用于 root 一次性引导：创建普通部署用户、配置免密 sudo、安装 SSH CA 公钥信任并配置 sshd。实际执行时通过额外变量覆盖为 root（避免 inventory 中 `ansible_user` 影响引导）。

master-1..3 已在前期引导完成；node-1 在凭据问题解除后执行：

```bash
cd /opt/codes/k8s
export PYTHONPATH=/home/zhangsan/ansible
# 从 .env 读取 ROOT_PASSWD，写入临时 vars 文件（0600），执行后删除
/home/zhangsan/ansible/bin/ansible-playbook \
  -i inventories/sample/hosts.ini playbooks/bootstrap.yml \
  --limit node-1 -e @/tmp/opencode/bootstrap-node1-vars.json
```

node-1 结果：`ok=9 changed=5 failed=0`，关键变更包括创建 `zhangsan`、写入 sudoers、安装 `/etc/ssh/trusted-user-ca-keys.pem`、配置 `TrustedUserCAKeys`、重启 sshd。

### 3.3 签发/续签 SSH 用户证书

```bash
cd /opt/codes/k8s
export PYTHONPATH=/home/zhangsan/ansible
make renew-ssh-ca INVENTORY=inventories/sample/hosts.ini \
  SSH_CA_KEY_PATH=~/.ssh/k8s-ssh-ca \
  ANSIBLE_PLAYBOOK=/home/zhangsan/ansible/bin/ansible-playbook
```

验证：

```bash
ssh -o BatchMode=yes zhangsan@192.168.165.71 'id -un; sudo -n true && echo SUDO_OK'
ssh -o BatchMode=yes zhangsan@192.168.165.74 'id -un; sudo -n true && echo SUDO_OK'
# zhangsan / SUDO_OK
```

## 4. 制品准备（规避目标机外网下载慢/失败）

目标机访问 `dl.k8s.io`/GitHub/部分 registry 不稳定。实际采用“控制端下载 + 分发到目标机 `/opt/k8s-artifacts`”策略：

- 控制端下载目录：`/tmp/opencode/artifacts`
- 下载方式：Kubernetes/etcd/runc/cilium-cli 使用官方源或 `gh-proxy.org` 加速；containerd 使用可用镜像源。
- 分发方式：对 master-1..3 使用 `ssh + tar` 流式拷贝；node-1 因最小化系统缺少 `tar`，使用 `scp` 拷贝全部制品到 `/opt/k8s-artifacts`。

已分发制品（共 10 个）：

- `kube-apiserver` `kube-controller-manager` `kube-scheduler` `kubelet` `kube-proxy` `kubectl`
- `etcd-v3.5.13-linux-amd64.tar.gz`
- `containerd-1.7.16-linux-amd64.tar.gz`
- `runc`
- `cilium-linux-amd64.tar.gz`

`roles/download` 在 `artifact_checksum_mode: auto` 且本地缓存已存在时跳过重新下载，但仍计算 sha256 并生成 `/opt/k8s-artifacts/checksums-manifest.yml`。

## 5. 集群部署（master）

### 5.1 执行命令

```bash
cd /opt/codes/k8s
export PYTHONPATH=/home/zhangsan/ansible
/home/zhangsan/ansible/bin/ansible-playbook \
  -i inventories/sample/hosts.ini playbooks/site.yml --limit masters
```

最终成功执行日志：`/tmp/opencode/deploy-masters-7.log`（`EXIT=0`）。

### 5.2 site.yml 实际阶段

`playbooks/site.yml` 按顺序执行：

1. `preflight` + `prepare` + `download`（所有目标节点，本次 limit 为 masters）
2. `containerd`
3. `pki`（master-1 生成并分发）
4. `etcd`（3 节点 TLS 集群）
5. `kubernetes_control_plane` + `ha`（apiserver/controller-manager/scheduler + haproxy/keepalived VIP）
6. `kubernetes_node`（kubelet/kube-proxy）
7. `cilium`（master-1 安装/收敛）
8. master taint（`node-role.kubernetes.io/control-plane:NoSchedule`）

### 5.3 关键结果

- etcd：3 节点健康检查通过。
- kube-apiserver/controller-manager/scheduler：三台 master 均启动并就绪。
- VIP：`192.168.165.70:6443` `/healthz` 返回 `ok`，keepalived/haproxy 均为 `active`。
- Cilium：安装成功，Agent/Operator Pod 运行正常。
- master taint：已应用 `NoSchedule`。

## 6. node-1 扩容

### 6.1 执行命令

```bash
cd /opt/codes/k8s
export PYTHONPATH=/home/zhangsan/ansible
make scale INVENTORY=inventories/sample/hosts.ini LIMIT=node-1 \
  ANSIBLE_PLAYBOOK=/home/zhangsan/ansible/bin/ansible-playbook
```

最终成功执行日志：`/tmp/opencode/scale-node1-2.log`（`EXIT=0`）。

### 6.2 scale.yml 实际阶段

1. 在 `masters[0]` 上执行 `pki`：为本次扩容节点签发 kubelet/kube-proxy 相关证书并分发。
2. 在 `node-1` 上执行：`preflight` → `prepare` → `download` → `containerd` → `kubernetes_node`。
3. 输出节点加入完成提示（最终以控制面 `kubectl get nodes` 为准）。

### 6.3 结果

- node-1 成功加入集群并进入 `Ready`。
- `kubelet`、`kube-proxy`、`containerd` 在 node-1 上均为 `active`。
- Cilium 自动在 node-1 创建 Agent Pod（`cilium-tvpxm`）并 `Running`。

## 7. 验收结果

在 master-1 上执行（需要 kubeconfig）：

```bash
sudo env KUBECONFIG=/etc/kubernetes/admin.conf kubectl get nodes -o wide
sudo env KUBECONFIG=/etc/kubernetes/admin.conf kubectl get pods -A -o wide
curl -sk https://192.168.165.70:6443/healthz
```

验收摘要：

```text
NAME       STATUS   ROLES    VERSION   INTERNAL-IP      CONTAINER-RUNTIME
master-1   Ready    <none>   v1.38.0   192.168.165.71   containerd://1.7.16
master-2   Ready    <none>   v1.38.0   192.168.165.72   containerd://1.7.16
master-3   Ready    <none>   v1.38.0   192.168.165.73   containerd://1.7.16
node-1     Ready    <none>   v1.38.0   192.168.165.74   containerd://1.7.16
```

```text
master-1/2/3 taint: node-role.kubernetes.io/control-plane:NoSchedule
node-1 taint: <none>
```

```text
kube-system  cilium-98kgk                      1/1 Running  master-3
kube-system  cilium-q72l5                      1/1 Running  master-1
kube-system  cilium-rq85q                      1/1 Running  master-2
kube-system  cilium-tvpxm                      1/1 Running  node-1
kube-system  cilium-operator-666f567bb5-6q4c5  1/1 Running  master-2
kube-system  cilium-operator-666f567bb5-9gsvm  1/1 Running  master-1
```

VIP 健康检查：

```text
curl -sk https://192.168.165.70:6443/healthz  # ok
```

## 8. 问题与修复记录

| 问题 | 现象/影响 | 处理 |
|---|---|---|
| 目标主机拒绝 SSH 公钥/证书 | 无法以 `zhangsan` 直接登录 71-74 | 先确认控制端证书有效；改走 root 一次性引导 + SSH CA 信任配置 |
| node-1 root 登录被拒 | 无法 bootstrap node-1 | 再次确认使用 `.env` 中同一 `ROOT_PASSWD`；目标机将 `PermitRootLogin` 设为 `yes` 后登录成功 |
| `ansible.cfg` 回调配置不兼容 | ansible-core 2.20 启动失败 | `stdout_callback = yaml` 调整为 `result_format = yaml` |
| inventory `ansible_user` Jinja 未加引号 | 解析异常风险 | `ansible_user="{{ deploy_user.name }}"` |
| Rocky 10 最小化缺包 | 制品解压/证书生成/网络组件受阻 | `prepare` 补装 `tar`/`openssl`/`iptables-nft`/`conntrack-tools` 等 |
| 外网下载慢/超时 | 下载阶段不可控 | 控制端预下载并分发到 `/opt/k8s-artifacts`；`download` auto 模式命中缓存跳过重下 |
| `kubectl apply -f -` 的 `argv` 中 `-` 被解析为 `None` | kube-proxy RBAC 失败 | YAML 中将 `-` 写为 `'-'` |
| `ansible.posix.seboolean` 缺 Python 绑定 | HA SELinux 任务失败 | 改用系统命令 `getsebool`/`setsebool -P` |
| K8s 1.38 apiserver 默认不允许特权容器 | Cilium 安装失败 | apiserver 增加 `--allow-privileged=true` |
| Cilium 首次失败残留 Helm release | 重跑 `cilium install` 不幂等 | 清理残留；角色改为“release 存在则 upgrade，否则 install”，并设置 `kubeProxyReplacement=false` |
| taint 任务未按预期执行 | master 无 `NoSchedule` taint | `site.yml` 改为 `include_role` 调用 `kubernetes_control_plane/tasks/taint.yml` |
| `bootstrap.yml` 的 `remote_user` 被 inventory 覆盖 | node-1 bootstrap 误用 `zhangsan` 连接 | 改为 `vars.ansible_user`；执行时可显式覆盖为 root |
| scale 分发 PKI 时目标目录不存在 | node-1 扩容中断 | `pki` 角色先在目标节点创建证书目录后再分发 |

## 9. 代码/文档变更

本次相关提交：

- `b383c61` `feat: complete real-deployment roles and record 3-master cluster bring-up`
- `9161213` `fix: unblock node-1 bootstrap and scale path`

变更要点（摘要）：

- 补齐并修复 `prepare/download/pki/etcd/containerd/ha/kubernetes_control_plane/kubernetes_node/cilium/renew_ssh_ca` 等角色。
- 修复 `site.yml` taint 调用方式；完善 `scale.yml` 新节点 PKI 分发路径。
- 修复 `bootstrap.yml` root 引导用户覆盖问题。
- 更新 inventory/Makefile/文档与契约测试，新增本次部署记录文档。

## 10. 风险与后续建议

已知未覆盖项：

- 未做业务 Pod 跨节点调度与网络连通性实测（仅确认节点 Ready、Cilium Pod Running）。
- 未在真实环境演练 `renew-k8s-certs.yml` 与 `upgrade.yml`。
- 目标机外网不稳定，后续扩容建议继续使用预置制品或可信镜像源。

建议下一步：

1. 部署一个测试 Deployment/DaemonSet，确认 Pod 可调度到 `node-1` 且跨节点通信正常（`specify.verify`）。
2. 在维护窗口演练 `renew-k8s-certs` 与一次 patch 升级流程，补充实测记录（`specify.next`）。
3. 如需继续扩容，先确认目标机 root/sshd 凭据策略，再执行 `bootstrap` → `renew-ssh-ca` → `make scale LIMIT=<node>`。
