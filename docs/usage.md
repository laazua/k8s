# 部署与运维手册

本仓库用 Ansible 以**二进制方式**部署高可用 Kubernetes：CRI=containerd，CNI=Cilium，
控制面高可用，业务只调度到 worker，可加节点、可升级/回滚。

- 需求与架构：[`spec.md`](harness/state/spec.md)
- 全部可配置项（899 个默认变量，自动生成）：[`variables.md`](variables.md)
- 端到端验收：`make test-e2e-full`（见 [`tests/e2e/README.md`](../tests/e2e/README.md)）

## 前置条件

- 控制面 ≥3 台、etcd 奇数成员、worker ≥1 台；RedHat/Debian 家族（一级支持）。
- 所有节点：`ansible` 免密 SSH、`become` 可用、时间同步、主机名可解析。
- 所有节点：`openssl`、`tar`、`unzip` 由 `roles/base` 统一安装并校验（包名按 `ansible_os_family` 映射，可用 `base_dep_package_openssl/tar/unzip` 覆盖）；缺失时 fail fast 并给出修复提示。
- 控制面主机：已安装 `kubectl` 到 `/usr/local/bin/kubectl`（cluster-addons 清单 apply 与升级使用）。
- 控制面主机：`keepalived`、`haproxy` 由 role 负责安装；发行版仓库需可达或已配代理。
- 制品：官方二进制 + **强制 sha256 校验**；可走代理或预置本地制品目录（见下文）。

```bash
# 在仓库根目录执行；确认 ansible 可用
make syntax
ansible --version
```

## 执行身份（ansible_user 与 become）

本仓库所有入口 playbook（`control-plane.yml`、`node.yml`、`add-node.yml`、`taints.yml`、`upgrade.yml`）
均在 play 级设置 `become: true`，以 `sudo` 切换到 root 执行需要特权的任务。
**推荐以普通用户免密 SSH + 免密 sudo（NOPASSWD）** 运维节点，不直接使用 root 账户：

```ini
# inventory/hosts.ini 示例
[k8s_cluster:vars]
ansible_user=zhangsan               # 以普通用户 SSH 登录
ansible_become_method=sudo          # 默认即为 sudo，可省略
```

如果节点尚未配置 `NOPASSWD`，部署时需加 `-K` 参数，Ansible 会交互询问 sudo 密码：

```bash
ansible-playbook -i inventory/hosts.ini playbooks/site.yml -K
```

也可通过变量 `ansible_become_password` 传入（不推荐明文写入 inventory，建议结合 ansible-vault）：

```bash
ansible-playbook -i inventory/hosts.ini playbooks/site.yml \
  -e ansible_become_password='your_sudo_pass'
```

> [!NOTE]
> `add-node.yml` 中的 `verify` 和 `validate` 任务通过 `delegate_to: "{{ add_node_verify_delegate }}"` 在控制节点上执行 kubectl，该任务**同样继承 play 级 become: true**，因此控制端也需要 sudo 权限（或配置 NOPASSWD）。

## inventory

从示例复制后按真实拓扑填写。`[k8s_master]` 是控制面，`[k8s_node]` 是业务节点，
`[etcd]` 默认与控制面同机（可独立）。

```bash
cp inventory/hosts.example inventory/hosts.ini
$EDITOR inventory/hosts.ini
```

```ini
[k8s_master]
k8s-master-01 ansible_host=10.0.0.11
k8s-master-02 ansible_host=10.0.0.12
k8s-master-03 ansible_host=10.0.0.13

[etcd]
k8s-master-01 ansible_host=10.0.0.11
k8s-master-02 ansible_host=10.0.0.12
k8s-master-03 ansible_host=10.0.0.13

[k8s_node]
k8s-node-01 ansible_host=10.0.0.21
```

## 可配置项

所有可调参数集中在 `inventory/group_vars/` 与各 role 的 `defaults/main.yml`；
**完整台账见自动生成的 [`docs/variables.md`](variables.md)**（`make test-e2e-full` 会校验文档与 defaults 不漂移）。
覆盖优先级：`-e` / host_vars > group_vars（inventory/group_vars）> role defaults。

常用覆盖项：

| 变量 | 作用 | 默认 |
| --- | --- | --- |
| `k8s_version` | Kubernetes 版本（只改这里） | `1.31.0` |
| `k8s_topology` | 拓扑：`hybrid`（默认，master 兼作 Node）/ `control-plane-only` | `hybrid` |
| `k8s_vip` | 控制面 VIP（keepalived/kube-vip） | `10.0.0.100` |
| `k8s_apiserver_port` | apiserver 端口 | `6443` |
| `k8s_service_cidr` | Service 网段 | `10.96.0.0/12` |
| `k8s_pod_cidr` | Pod 网段 | `10.244.0.0/16` |
| `k8s_artifact_dir` | 二进制制品缓存目录 | `/opt/k8s/artifacts` |
| `containerd_version` | containerd 版本 | `2.0.0` |
| `cilium_version` | Cilium 版本 | `1.16.3` |
| `upgrade_version` | `playbooks/upgrade.yml` 目标版本 | `{{ k8s_version }}` |

```bash
# 示例：改版本 / VIP / 网段
ansible-playbook -i inventory/hosts.ini playbooks/site.yml \
  -e k8s_version=1.32.13 -e k8s_vip=10.0.0.100 -e k8s_pod_cidr=10.244.0.0/16
```

## 代理

下载 role 统一读取 `proxy_env`（同时作用于 get_url / uri），不散落在任务里。
代理只影响下载，不影响 Ansible SSH。

```yaml
# inventory/group_vars/all/main.yml
proxy_env:
  http_proxy: "http://proxy.example.com:3128"
  https_proxy: "http://proxy.example.com:3128"
  no_proxy: "127.0.0.1,localhost,10.0.0.0/8"
```

```bash
# 临时走代理
ansible-playbook -i inventory/hosts.ini playbooks/site.yml \
  -e '{"proxy_env":{"http_proxy":"http://proxy:3128","https_proxy":"http://proxy:3128","no_proxy":"10.0.0.0/8"}}'
```

## 离线

优先用本地制品缓存：`download_cache_dir` 命中且 sha256 相符时**不发网络请求**。
支持 `file://` 本地源；生产离线环境把制品预置到 `k8s_artifact_dir` 即可。

```bash
# 1) 在有网机器预取制品（任选官方地址），落到 k8s_artifact_dir
# 2) 离线机器上确认缓存命中
ls -l /opt/k8s/artifacts

# 3) 用本地制品目录部署（各 role 复用同一缓存）
ansible-playbook -i inventory/hosts.ini playbooks/site.yml \
  -e k8s_artifact_dir=/opt/k8s/artifacts
```

> 离线必须固定 sha256（role 不接受“制品已存在”自证）；版本与 sha 表见各 role defaults。

## 部署

一条命令：`make deploy`（等价于对 `playbooks/site.yml` 执行 ansible-playbook）。
先控制面、再工作节点；重复执行幂等（changed=0）。

```bash
make deploy INVENTORY=inventory/hosts.ini
```

```bash
# 等价的手工命令（便于加 -e / --tags）
ansible-playbook -i inventory/hosts.ini playbooks/site.yml
ansible-playbook -i inventory/hosts.ini playbooks/site.yml --tags control-plane
ansible-playbook -i inventory/hosts.ini playbooks/site.yml --tags node
```

> **真实部署环境注意（T022 / spec C16）**：
> - `group_vars` 必须位于 inventory 同级目录（`inventory/group_vars/`）；根级 `group_vars/` 在该
>   inventory 下不生效（实测 VIP 未定义问题来源）。
> - haproxy 前端 `k8s_apiserver` 经 `haproxy_port`（默认 `16443`）暴露 VIP；后端直连
>   `k8s_apiserver_port`（默认 `6443`）真实 apiserver。
> - RedHat 系 SELinux：haproxy 前端绑定需 `sudo setsebool -P haproxy_connect_any=1`。
> - kubelet 客户端证书/私钥/CA 由 T004/T014 签发流程提供（缺省 fail-fast，属预期流程）。

## 验证

```bash
kubectl get nodes -o wide
kubectl get pods -A
kubectl -n kube-system get deploy,svc
```

```bash
# 仓库自带的冒烟（真机模式需要一个可用的 kubeconfig）
KUBECONFIG=/etc/kubernetes/admin.conf make smoke-e2e
```

## 调度约束

拓扑由 `k8s_topology` 显式决定（非法值在任何主机变更前 fail fast）：

- **`hybrid`（默认）**：master 兼作 Node——`control-plane.yml` **显式装配** `containerd`/`kubelet`/`kube-proxy`
  （kube-proxy 为 systemd 二进制，不是 DaemonSet）；kubelet 凭据由 PKI 权威机按 node 同一流程签发/分发，
  master 真实注册为 Node 且 `Ready`。`make deploy`（`site.yml`）会自动调用 `taints.yml`，为三 master 写入
  `node-role.kubernetes.io/control-plane:NoSchedule` 污点与角色标签（幂等）；不带 toleration 的业务 Pod 不得落 master。
- **`control-plane-only`**：master 非 Node。master 不装、不运行 containerd（CRI + CNI plugins）——
  control-plane-only 下 containerd 运行时只属 `[k8s_node]`，由 `node.yml` 装配，kubelet 同理；
  `control-plane.yml` 会幂等停止/禁用历史上残留的 kubelet 与 containerd
  （仅当该主机不在 `[k8s_node]`），不安装也不启动它们，也不卸载二进制；`taints.yml` 在该模式下 end_play，不产生/不等待 master Node 污点任务。
  **已知遗留**：从 hybrid 切换到 control-plane-only 后，已注册的 master Node 对象可能残留在 API（`kubectl get nodes` 仍可见），
  本仓库不做破坏性自动删除；如需清理请人工确认后 `kubectl delete node <master>`。切回 hybrid 后 master 会重新注册并收敛。

两种模式都要求 CNI/DNS 容忍控制面污点（Cilium `operator: Exists`、CoreDNS 容忍 `control-plane:NoSchedule`）。
重复执行 `changed=0`；`--check` 只读、不写 API。

```bash
# 默认 hybrid；切换到 control-plane-only（master 非 Node，不装运行时）
ansible-playbook -i inventory/hosts.ini playbooks/site.yml -e k8s_topology=control-plane-only

ansible-playbook -i inventory/hosts.ini playbooks/taints.yml --tags taints
ansible-playbook -i inventory/hosts.ini playbooks/taints.yml --tags taints --check
kubectl get nodes -o custom-columns=NAME:.metadata.name,TAINTS:.spec.taints
```

## 加节点

把新节点加入 `[k8s_node]`，只对该节点执行 `playbooks/add-node.yml`：
**新节点无需预分发 CA/kubelet 凭据**（C24/A27/D14）；只签本节点 kubelet 证书、**绝不重建/轮换 CA**、
不重启既有节点；连跑第二次 changed=0；`--check` 零写入（只读判定仍执行）。

```bash
# 1) 编辑 inventory，把新节点写进 [k8s_node]（新节点本地无 /etc/kubernetes/pki 也可）
# 2) 只对新节点执行（-l 限定目标）——单条命令完成凭据自举 + 加入
ansible-playbook -i inventory/hosts.ini playbooks/add-node.yml -l k8s-node-02
# 3) 控制端读回注册结果
kubectl get node k8s-node-02
```

**加节点凭据自举（默认 `add_node_cert_mode=sign`）**：

- 在 `add-node:validate` **之前**，从 **PKI 权威机**取得既有 `ca.crt`；
  权威机默认 `[k8s_master]` 首台，可用 `add_node_pki_authority` 覆盖为实际持 CA 私钥的 master；
  权威机 CA 证书+私钥路径用 `add_node_authority_ca_cert` / `add_node_authority_ca_key`
  （默认 `add_node_authority_pki_dir`=权威机 `{{ k8s_config_dir }}/pki` 下 `ca.crt`/`ca.key`，`add_node_authority_pki_dir` 可覆盖）。
- **由权威机用既有 CA 签发本节点 kubelet cert/key** 并分发到新节点：
  `CN=system:node:<节点名>`、`O=system:nodes`、eku=`serverAuth,clientAuth`、
  SAN=节点名 + 节点 IP + `localhost` + `127.0.0.1` + `add_node_kubelet_extra_sans`；
  分发 `ca.crt`(0644) + kubelet cert(0644) + kubelet key(0600)。
- **worker 不落 `ca.key`**：CA 私钥仅保留在权威机，**绝不复制到 worker**；add-node 只消费既有 CA，**绝不新建/轮换 CA**。
- **权威机 CA 缺失 → fail fast**（不落新证书、不新建 CA）；**节点 CA 与权威机/记录不一致 → 显式失败**；
  **内容级幂等**（sha256 基线 + 链/有效期/CN/O 判定；节点已有有效凭据不重签；第二次 `changed=0`；leaf 篡改自愈）。
- 执行身份：普通用户 + 免密 sudo；`delegate_to` 权威机任务继承 play 级 `become`，**控制端也需 sudo**（见上文）；
  `delegate_to` 连接从控制端发起。详见变量 `add_node_*`（`docs/variables.md`）。

```bash
# 权威机覆盖示例（非首台 master 持 CA 私钥）
ansible-playbook -i inventory/hosts.ini playbooks/add-node.yml -l k8s-node-02 \
  -e add_node_pki_authority=k8s-master-02
```

> **运维预分发路径（air-gapped/审批流，不回退）**：`-e add_node_cert_mode=preissued`
> 要求节点已有 `ca.crt` + 由集群 CA 签发的 kubelet cert/key（CN=`system:node:<节点名>`、O=`system:nodes`），
> **不要求权威机签发**、不读取权威机 CA；**worker 仍不应持有 `ca.key`**。

## 升级

相邻 minor 升级；升级前自动备份 etcd 快照、证书与二进制。
控制面 `serial: 1` 逐台升级，再升级工作节点。

```bash
# 升级到 1.32.13（控制面）
ansible-playbook -i inventory/hosts.ini playbooks/upgrade.yml \
  -e upgrade_version=1.32.13 --limit k8s_master
# 再升级工作节点
ansible-playbook -i inventory/hosts.ini playbooks/upgrade.yml \
  -e upgrade_version=1.32.13 --limit k8s_node
# 验证
kubectl get nodes -o wide
```

## 回滚

回滚与升级是同一 role，由 `upgrade_action=rollback` 分派；回滚使用升级前备份的
etcd 快照与二进制。多成员 etcd 必须显式声明成员身份与初始集群，否则拒绝执行：

- `upgrade_rollback_etcd_member_name`：本机 etcd 成员名（如 `etcd1`）
- `upgrade_rollback_etcd_initial_peer_url`：该成员 peer URL
- `upgrade_rollback_etcd_initial_cluster`：完整成员列表（`etcd1=https://…` 逗号分隔）
- `upgrade_rollback_etcd_data_dir`：数据目录（与控制面同机时要指向成员子目录）

```bash
ansible-playbook -i inventory/hosts.ini playbooks/upgrade.yml \
  -e upgrade_action=rollback -e upgrade_version=1.31.0 --limit k8s_master \
  -e upgrade_rollback_etcd_member_name=etcd1 \
  -e upgrade_rollback_etcd_initial_peer_url=https://10.0.0.11:2380 \
  -e upgrade_rollback_etcd_initial_cluster=etcd1=https://10.0.0.11:2380,etcd2=https://10.0.0.12:2380,etcd3=https://10.0.0.13:2380
```

## SSH CA 免密登录与免密提权

通过 SSH User CA 信任节点登录，并为运维用户配置受控 sudo NOPASSWD。**CA 私钥/用户私钥不入库**，
只消费 CA 公钥内容或控制端公钥文件路径。

### 使用示例

**1) 准备 CA 公钥（私钥离线保管）**

```bash
# 在安全机器上生成 SSH User CA（仅示例；私钥不要放进仓库）
ssh-keygen -t ed25519 -f /secure/ssh_user_ca -C "k8s-user-ca"
# 公钥：/secure/ssh_user_ca.pub  -> 分发到 Ansible 控制端
# 私钥：/secure/ssh_user_ca      -> 离线保管，仅签发用户证书时使用
```

**2) 配置变量**

`inventory/group_vars/all/main.yml`：

```yaml
# 推荐：用控制端公钥文件路径（避免把长公钥塞进命令行）
ssh_ca_pubkey_file: "/secure/path/ssh_user_ca.pub"

# 运维用户（默认对齐 ansible_user）
ssh_ca_user: "ops"
ssh_ca_user_manage: true

# sudoers 规则（按需收窄；默认 NOPASSWD:ALL）
ssh_ca_sudoers_rule: "ops ALL=(ALL) NOPASSWD:ALL"

# 可选：启用 principals（节点只信任带指定 principal 的证书）
# ssh_ca_principals_file: "/etc/ssh/auth_principals/%u"
# ssh_ca_principals: ["ops", "k8s-admin"]
```

也可临时用 `-e` 传入（适合一次性验证）：

```bash
ansible-playbook -i inventory/hosts.ini playbooks/ssh-ca.yml \
  -e 'ssh_ca_pubkey="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA... k8s-user-ca"' \
  -e ssh_ca_user=ops
```

**3) 仅运行 ssh-ca role（最小范围）**

```bash
ansible-playbook -i inventory/hosts.ini playbooks/ssh-ca.yml
```

**4) 幂等验证**

```bash
ansible-playbook -i inventory/hosts.ini playbooks/ssh-ca.yml
# 期望：changed=0 failed=0
```

**5) 签发用户证书并登录验证**

```bash
# 在签发机上用仓库脚本签发（CA 私钥保持在仓库外）
scripts/ssh_user_cert.sh \
  --ca-key /secure/ssh_user_ca \
  --pubkey ~/.ssh/id_ed25519.pub \
  --principals ops \
  --identity "ops-$(date +%F)" \
  --validity +8h

# 使用证书登录节点（ssh 会自动使用同名 -cert.pub）
ssh -i ~/.ssh/id_ed25519 ops@<node-ip>

# 验证免密提权
ssh -i ~/.ssh/id_ed25519 ops@<node-ip> 'sudo -n id'
# 期望：uid=0(root) ...
```

关键变量（完整见 `docs/variables.md`）：`ssh_ca_pubkey`/`ssh_ca_pubkey_file`、
`ssh_ca_trusted_user_ca_keys_file`、`ssh_ca_principals_file`/`ssh_ca_principals`、
`ssh_ca_user`、`ssh_ca_sudoers_file`、`ssh_ca_sudoers_rule`。缺少 CA 公钥时 role 会 fail fast
并提示修复变量；sshd 配置写入前执行 `sshd -t` 校验，sudoers 使用 `visudo -cf` 校验。

### SSH 用户证书签发与续签

节点侧信任由 `ssh-ca` role 完成（`TrustedUserCAKeys` 不变）；用户侧证书由受控脚本
`scripts/ssh_user_cert.sh` 签发/续签。**CA 私钥不入库、不复制进仓库**，必须通过外部路径传入。

```bash
# 签发用户证书（默认有效期 +8h，可用 --validity 覆盖）
scripts/ssh_user_cert.sh \
  --ca-key /secure/ssh_ca \           # CA 私钥外部路径（仓库外）
  --pubkey ~/.ssh/id_ed25519.pub \    # 用户公钥
  --principals ops \                  # principals（逗号分隔）
  --identity "ops-$(date +%F)" \      # 证书 identity
  --validity +8h \                    # 可覆盖，如 +1d
  --out ~/.ssh/id_ed25519-cert.pub
```

脚本行为：缺输入/CA 私钥不存在/用户公钥不存在/ssh-keygen 不可用时 fail fast；签发成功后将证书权限设为
`0600`，并输出证书路径、principals、identity、有效期及 `ssh-keygen -L` 详情。

**续签（重签替换）**：证书到期前用同一命令重新签发，覆盖旧 `*-cert.pub`；节点 `TrustedUserCAKeys` 不变，无需改节点配置。
建议 identity 带日期/批次便于审计。

**轮换约定**：CA 密钥轮换时，先用新 CA 公钥更新节点 `ssh_ca_pubkey` 并执行 `playbooks/ssh-ca.yml`（可过渡期同时信任新旧 CA，视运维窗口），再用新 CA 私钥签发用户证书；旧 CA 退出后从节点移除。CA 私钥始终离线保管，不入库。

## K8s 集群证书有效期与续签

PKI 由 `pki` role 生成，默认落盘 `/etc/kubernetes/pki`。

### 有效期

| 对象 | 默认有效期 | 变量 |
| --- | --- | --- |
| CA（kubernetes / etcd / front-proxy） | 3650 天 | `pki_ca_duration_days` |
| leaf（apiserver / etcd / kubelet / front-proxy-client / admin 等） | 3650 天 | `pki_cert_duration_days` |
| ServiceAccount `sa.key` / `sa.pub` | 无有效期（非证书） | — |

续期窗口 `pki_renew_before_seconds` 默认 `2592000` 秒（30 天）：证书剩余有效期进入窗口、已过期、损坏、与私钥不匹配，或签发 CA 被重建时，`pki` role converge 会重签；仍有效且匹配的证书不会被覆盖（`changed=0`）。

### 检查证书到期

```bash
# 默认扫描 /etc/kubernetes/pki，预警窗口 30 天
scripts/pki_cert_check.sh

# 或指定目录/窗口
scripts/pki_cert_check.sh --dir /etc/kubernetes/pki --warn-days 30

# Makefile 快捷方式
make pki-check PKI_DIR=/etc/kubernetes/pki PKI_WARN_DAYS=30
```

输出每张证书的状态与剩余天数：`OK`（窗口外）、`WARN`（窗口内）、`EXPIRED`（已过期）、`INVALID`（无法解析）。存在 `WARN/EXPIRED/INVALID` 时退出码 1；目录不存在或无证书时退出码 2。建议纳入日常巡检/监控。

### 续签

续签复用 `pki` role 的幂等重签能力，不需要手工逐文件执行 openssl：

```bash
# 普通续签：证书进入续期窗口/过期/不匹配时自动重签
ansible-playbook -i inventory/hosts.ini playbooks/site.yml --tags pki

# 强制重签（例如 SAN 集合变化；属于破坏性操作，务必在维护窗口执行）
ansible-playbook -i inventory/hosts.ini playbooks/site.yml --tags pki -e pki_force_regen=true
```

边界：

- 仍有效且与私钥匹配的证书不会被覆盖；只有窗口内/过期/损坏/不匹配/CA 重建才重签。
- **SAN 集合变化不会自动触发重签**，必须显式 `pki_force_regen=true`（或删除旧证书）；例外：apiserver 证书若缺少 `k8s_vip`，role 会自动删除旧 apiserver 证书令其按当前 SAN 重签。
- CA 私钥仅在缺失或与证书不匹配时重建；CA 重建会连带重签其签发的 leaf。
- 强制重签可能造成组件短暂不可用；不要在生产高峰执行。

### 续签后组件重启

证书在进程启动时读取；重签后需滚动重启相关组件（一次一个节点/实例，确认健康后再继续），避免同时中断控制面或 etcd quorum：

```bash
# 控制面（先 etcd 单实例滚动，再 apiserver/controller-manager/scheduler）
sudo systemctl list-units 'etcd*' --no-legend   # 找到实际 unit
sudo systemctl restart etcd.service             # 默认 per-host；co-located 为 etcd-<member>.service
sudo systemctl restart kube-apiserver kube-controller-manager kube-scheduler

# 工作节点（kubelet / kube-proxy）
sudo systemctl restart kubelet kube-proxy
```

`admin.conf` / `kubelet.conf` / `kube-proxy.conf` 等 kubeconfig 内嵌的客户端证书由同一 PKI 文件渲染；续签后同样需要重启使用它们的组件。重启后执行 `scripts/pki_cert_check.sh` 与 `kubectl get nodes` 验证。

## 已知限制

本仓库的验收在**单宿主**沙箱中真实执行（真实 etcd/apiserver/kubelet/containerd 进程，
但共用一台机器）；以下项目**未在本仓库 CI 中验证**，上真机前须补验：

- **单宿主**：全部测试用 `$SB` 前缀在一台机器上模拟多节点，未验证真实 **多节点** 网络拓扑、
  跨机 SSH 与 etcd 选主；真机请按上文 inventory 复跑 `make deploy` 后再验。
- **无镜像 / registry 不可达**：沙箱拉不到业务镜像，系统 Pod 与 Cilium/CoreDNS Pod
  不会 `Running`；只验证了清单可渲染、可 apply。真机需可达 registry 后复查。
- **多成员 etcd**：仓库只验证了单成员 TLS etcd；多成员回滚必须显式提供
  `upgrade_rollback_etcd_member_name` / `upgrade_rollback_etcd_initial_peer_url` /
  `upgrade_rollback_etcd_initial_cluster`，且未在真实 3 成员集群上执行过。
- **upgrade_manage_service=true 未验证**：沙箱无 systemd 启停，升级/回滚只验证了
  `upgrade_manage_service=false`；真机需确认服务重启顺序。
- **重启 kubelet**：加节点自愈（证书被替换后重签）需人工**重启 kubelet** 才生效；
  role 不主动重启，以免影响既有节点。
- **default callback**：`tests/upgrade` 的任务结果解析依赖 Ansible default callback；
  改用其它 callback（如 `yaml`）会让 `task_status` 解析失败，测试会显式报错。
- **磁盘 6G**：`make test-e2e-full` 运行前要求 `/tmp/opencode` 至少 **6G** 余量，
  否则前置守卫直接失败（避免磁盘写满造成假 FAIL）。
- **SIGKILL 清理**：沙箱不调用 `systemctl` 启停宿主服务，退出时只对本次启动的
  `$SB/usr/local/bin/*` 进程发送 **SIGKILL**，并只清理本次新建的 kubepods slice。
- **沙箱高位端口**：全流程测试占用 16443/12379/20250/20248/20251/20249/20257/20259，
  端口被占用时测试会前置失败，不静默降级。
