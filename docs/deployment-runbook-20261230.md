# 真实部署过程记录（2026-12-30）

## 1. 环境信息

- 控制端：`192.168.165.86`（本机，用户 `zhangsan`）
- 目标清单：`inventories/sample/hosts.ini`
  - master-1 `192.168.165.71`
  - master-2 `192.168.165.72`
  - master-3 `192.168.165.73`
  - node-1 `192.168.165.74`
- 部署用户：`zhangsan`（`deploy_user.name`）
- 控制面 VIP：`192.168.165.70:6443`
- 版本：Kubernetes `1.38.0`，etcd `3.5.13`，containerd `1.7.16`，Cilium `1.15.5`
- 校验模式：`artifact_checksum_mode: auto`

## 2. 执行前检查

### 2.1 本地工具
- `sshpass`：已安装（`/usr/bin/sshpass`）
- `ansible-playbook`：本地可用（`/home/zhangsan/ansible/bin/ansible-playbook`，需 `PYTHONPATH=/home/zhangsan/ansible`）
- `make verify`：通过（36 passed，语法检查通过）

### 2.2 目标主机连通性/认证（阻塞）

对 71-74 执行 SSH 探测（BatchMode）：

```bash
ssh -o StrictHostKeyChecking=no -o BatchMode=yes -o ConnectTimeout=5 zhangsan@192.168.165.71 'hostname'
```

结果：4 台主机均返回 `Permission denied (publickey,gssapi-keyex,gssapi-with-mic,password)`。

进一步 `ssh -vvv` 观察到客户端已提供以下证书/密钥，但服务端均未接受：
- `/home/zhangsan/.ssh/id_ed25519-cert.pub`（ED25519-CERT，CA SHA256 `QbmZVJtqh6EK3rBJL9FNLD8tNB2JDnRayHPt69+zc/U`，Key ID `zhangsan@k8s-cluster`，主体 `zhangsan`，有效期 `2026-12-07T10:44:00` 至 `2027-01-06T10:45:50`）
- `/home/zhangsan/.ssh/id_rsa-cert.pub`（RSA-CERT）

**结论**：本地存在有效期内的 SSH 用户证书，但目标主机当前未信任该 CA（或 sshd 未配置匹配的 `TrustedUserCAKeys`/principals）。当前无法进入“阶段 A：root 引导”或“阶段 B：普通用户部署”。

### 2.3 一次性引导与 SSH CA 实际执行结果

- root 凭据来自 `.env` 的 `ROOT_PASSWD`（文件已 `.gitignore`，未入库）；最初 node-1（`.74`）登录被拒，确认是目标机 sshd 配置问题后改为 `PermitRootLogin yes`，再次使用 `.env` 中同一密码验证登录成功。
- 已对 master-1..3 与 node-1 执行 `playbooks/bootstrap.yml`：
  - 创建普通部署用户 `zhangsan`
  - 配置免密 sudo（`/etc/sudoers.d/zhangsan`）
  - 安装 `/etc/ssh/trusted-user-ca-keys.pem` 并在 `sshd_config` 设置 `TrustedUserCAKeys`，重启 sshd
- 复用控制端 CA：`/home/zhangsan/ssh-test/ca_key` → `~/.ssh/k8s-ssh-ca`、`~/.ssh/k8s-ssh-ca.pub`
- 已执行 `make renew-ssh-ca` 为 `zhangsan` 签发用户证书
- 验证结果：

```text
ssh -o BatchMode=yes zhangsan@192.168.165.71/72/73/74 'id -un; sudo -n true'  # 全部成功
```

- 目标机基线诊断：内核 `6.12.0-124.8.1.el10_1.x86_64`、SELinux Enforcing、firewalld 启用、swap 启用、`iptables-nft`/`conntrack-tools`/`openssl`/`tar` 缺失、`ip_forward=0`。

## 3. 标准执行流程

### 阶段 A：root 一次性引导
```bash
export PYTHONPATH=/home/zhangsan/ansible
/home/zhangsan/ansible/bin/ansible-playbook -i inventories/sample/hosts.ini playbooks/bootstrap.yml -u root -k
# 或提供 root 密码时使用 sshpass/EXTRA_ARGS（避免在命令历史中明文暴露）
```

### 阶段 B：SSH CA 免密配置（控制端签发 + 服务端信任）
1. 在控制端准备/生成 CA（私钥不入库）：
```bash
mkdir -p ~/.ssh && chmod 700 ~/.ssh
ssh-keygen -t ed25519 -f ~/.ssh/k8s-ssh-ca -C "k8s-ssh-ca"
```
2. 将 CA 公钥分发到目标主机 sshd（通过 bootstrap 的 `ssh_ca_pub_key` 或手工配置 `TrustedUserCAKeys`）。
3. 为 `zhangsan` 签发用户证书：
```bash
ssh-keygen -s ~/.ssh/k8s-ssh-ca -I zhangsan@k8s-cluster -n zhangsan -V +52w ~/.ssh/id_ed25519.pub
```
4. 验证：
```bash
ssh -o BatchMode=yes zhangsan@192.168.165.71 'hostname && sudo -n true && echo SUDO_OK'
```

### 阶段 C：部署集群（普通用户）
```bash
export PYTHONPATH=/home/zhangsan/ansible
# 本次先部署 3 台 master（node-1 凭据待补充）
/home/zhangsan/ansible/bin/ansible-playbook -i inventories/sample/hosts.ini \
  playbooks/site.yml --limit masters
# 全量部署（node-1 可用后）：
# make deploy INVENTORY=inventories/sample/hosts.ini ANSIBLE_PLAYBOOK=/home/zhangsan/ansible/bin/ansible-playbook
```

说明：目标机访问外网 registry/制品源不稳定，控制端预先通过代理/镜像下载全部制品并分发到
每台目标机的 `/opt/k8s-artifacts`。`download` 角色在 `auto` 模式检测到本地缓存已存在时跳过
`get_url`，仍会计算 sha256 并生成 `/opt/k8s-artifacts/checksums-manifest.yml`。

### 阶段 D：验收
```bash
ssh zhangsan@192.168.165.71
sudo env KUBECONFIG=/etc/kubernetes/admin.conf kubectl get nodes -o wide
sudo env KUBECONFIG=/etc/kubernetes/admin.conf kubectl get pods -A -o wide
curl -sk https://192.168.165.70:6443/healthz
```

## 4. 遇到的问题与优化记录

| 时间 | 问题 | 影响 | 处理/优化 |
|---|---|---|---|
| 2026-12-30 | 目标主机拒绝现有 ED25519/RSA 用户证书登录（publickey denied） | 无法执行 bootstrap/部署 | 诊断确认本地证书在有效期内但服务端不信任 CA；待补充 root/可用凭据后重新执行引导与 CA 信任配置；已将过程记录到本文档 |
| 2026-12-30 | `ansible-playbook` 不在默认 PATH | 命令执行不便 | 使用 `/home/zhangsan/ansible/bin/ansible-playbook` 并设置 `PYTHONPATH=/home/zhangsan/ansible`（与 `scripts/verify.sh` 一致） |
| 2026-12-30 | `ansible.cfg` 的 `stdout_callback = yaml` 在 ansible-core 2.20 报错 | 所有命令无法启动 | 修正为 `result_format = yaml` |
| 2026-12-30 | INI inventory 中 `ansible_user={{ deploy_user.name }}` 因含空格解析失败 | 变量解析异常 | 加引号：`ansible_user="{{ deploy_user.name }}"`，同步更新契约测试 |
| 2026-12-30 | Rocky 10 最小化系统缺少 `tar`/`openssl`/`iptables-nft`/`conntrack-tools` | 角色解压制品、生成 PKI 会失败 | `prepare` 角色补充安装 `tar`、`openssl`、`iptables-nft`、`conntrack-tools` |
| 2026-12-30 | 目标机访问 `dl.k8s.io`/`github.com` 下载速度极慢且频繁超时 | 下载阶段耗时不可控 | 控制端通过 `gh-proxy.org`/镜像并行下载并预置到目标 `/opt/k8s-artifacts`；`download` 角色在 `auto` 模式增加本地缓存存在性判断，避免重复下载 |
| 2026-12-30 | 角色骨架缺口：PKI 未生成 etcd/kubelet/kubeconfig、etcd 缺 TLS/集群参数、ha/control-plane 端口冲突、kubelet/kube-proxy 缺配置与 RBAC | 无法完成真实部署 | 已在本地补全对应 role（pki/etcd/containerd/control_plane/node/ha/cilium），并逐轮实际部署验证 |
| 2026-12-30 | `kubectl apply -f -` 在 YAML `argv` 中 `-` 未加引号被解析为 `None`，报错 `path "[None]" does not exist` | kube-proxy RBAC 配置失败 | 将 `argv` 中的 `-` 改为 `'-'` |
| 2026-12-30 | `ansible.posix.seboolean` 缺少 Python 绑定 `python3-libsemanage` | ha 角色 SELinux 步骤失败 | 改为调用系统自带 `getsebool`/`setsebool -P haproxy_connect_any on` |
| 2026-12-30 | Kubernetes 1.38 `kube-apiserver --allow-privileged` 默认 `false`，Cilium DaemonSet 特权 initContainer 被拒 | Cilium 安装失败 | 在 kube-apiserver 模板显式加入 `--allow-privileged=true` |
| 2026-12-30 | 首次 Cilium 安装失败后残留 Helm release 与 CRD，重跑 `cilium install` 报 `cannot re-use a name that is still in use` | 部署中断且不幂等 | 清理失败 release/CRD；cilium 角色增加 release 查询分支（不存在走 install，已存在走 upgrade），并显式设置 `kubeProxyReplacement=false` 与现有 kube-proxy 兼容 |
| 2026-12-30 | `site.yml` 中 role 列表项的 `tasks_from` 不生效，taint play 误跑 control_plane 全量任务，master 未打 taint | 业务负载可能调度到控制面 | 改为 `include_role` + `tasks_from: taint.yml`，并通过 `taint_control_plane` 控制开关 |
| 2026-12-30 | `scale.yml` 只跑节点角色，新增节点缺少 CA/kubelet/kube-proxy 证书与 kubeconfig | 新节点无法加入集群 | `scale.yml` 首个 play 复用 `pki` 角色向本次 `LIMIT` 内节点签发并分发证书；`Makefile scale` 限定 `masters[0]:$(LIMIT)` |
| 2026-12-30 | node-1（`192.168.165.74`）root 密码登录被拒 | 无法执行 node-1 bootstrap | 再次确认使用 `.env` 中同一 `ROOT_PASSWD`；目标机调整 `PermitRootLogin yes` 后登录成功，继续 bootstrap/扩容 |
| 2026-12-30 | `bootstrap.yml` 使用 `remote_user` 但 inventory 的 `ansible_user` 优先级更高，导致以 `zhangsan` 身份连接 bootstrap 失败 | node-1 bootstrap 首次失败 | 改为 `vars.ansible_user`；实际执行时通过额外变量覆盖为 root |
| 2026-12-30 | 扩容时 PKI 分发到 node-1 失败：目标机 `/etc/kubernetes/pki` 不存在 | `make scale` 中断 | `pki` 角色先在目标节点创建证书目录；重新执行扩容成功 |

## 5. 实际部署结果（2026-12-30）

- 部署范围：master-1/2/3 + node-1；master 侧 `site.yml --limit masters` 退出码 `0`（`/tmp/opencode/deploy-masters-7.log`），node-1 扩容 `make scale ... LIMIT=node-1` 退出码 `0`（`/tmp/opencode/scale-node1-2.log`）。
- 4 个节点均 `Ready`，Kubernetes `v1.38.0`，containerd `1.7.16`。
- master 节点均已添加 `node-role.kubernetes.io/control-plane:NoSchedule` taint；node-1 无该 taint。
- Cilium `1.15.5`：4 个 `cilium` Pod 与 2 个 `cilium-operator` Pod 均 `Running`，`kubeProxyReplacement=false` 保留 kube-proxy。
- VIP `192.168.165.70:6443` 健康检查结果连续为 `ok`；haproxy/keepalived 均为 `active`，VIP 位于 master-1。
- `kubernetes` Service ClusterIP 为 `10.96.0.1`。

验收命令摘录：

```text
NAME       STATUS   ROLES    AGE   VERSION   INTERNAL-IP      CONTAINER-RUNTIME
master-1   Ready    <none>   16h   v1.38.0   192.168.165.71   containerd://1.7.16
master-2   Ready    <none>   16h   v1.38.0   192.168.165.72   containerd://1.7.16
master-3   Ready    <none>   16h   v1.38.0   192.168.165.73   containerd://1.7.16
node-1     Ready    <none>   15h   v1.38.0   192.168.165.74   containerd://1.7.16

NAME       TAINTS
master-1   [map[effect:NoSchedule key:node-role.kubernetes.io/control-plane]]
master-2   [map[effect:NoSchedule key:node-role.kubernetes.io/control-plane]]
master-3   [map[effect:NoSchedule key:node-role.kubernetes.io/control-plane]]
node-1     <none>

NAMESPACE   NAME                               READY   STATUS    NODE
kube-system cilium-98kgk                       1/1     Running   master-3
kube-system cilium-q72l5                       1/1     Running   master-1
kube-system cilium-rq85q                       1/1     Running   master-2
kube-system cilium-tvpxm                       1/1     Running   node-1
kube-system cilium-operator-666f567bb5-6q4c5   1/1     Running   master-2
kube-system cilium-operator-666f567bb5-9gsvm   1/1     Running   master-1
```

## 6. 后续待补充

- 业务 Pod 调度验收（确认仅调度到非控制面节点）。
- 对 `renew-k8s-certs.yml` / `upgrade.yml` 做一次真实环境演练并补充记录。
