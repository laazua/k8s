# 部署与运维手册

本仓库用 Ansible 以**二进制方式**部署高可用 Kubernetes：CRI=containerd，CNI=Cilium，
控制面高可用，业务只调度到 worker，可加节点、可升级/回滚。

- 需求与架构：[`spec.md`](harness/state/spec.md)
- 全部可配置项（899 个默认变量，自动生成）：[`variables.md`](variables.md)
- 端到端验收：`make test-e2e-full`（见 [`tests/e2e/README.md`](../tests/e2e/README.md)）

## 架构

```
默认 hybrid：master 兼作 Node（带 control-plane:NoSchedule 污点，业务不落 master）
┌────────────────────── 控制面 (k8s_master) ──────────────────┐
│ etcd ×3 (HA) + keepalived (VRRP VIP) + haproxy (LB)          │
│ apiserver / controller-manager / scheduler                   │
│ containerd / kubelet / kube-proxy（hybrid 默认；cpo 可选关闭） │
└───────────────────────────────────────────────────────────┘
                               │ 业务 Pod（无 toleration）仅调度至
┌────────────────────── 数据面 (k8s_node) ──────────────────┐
│ containerd / kubelet / kube-proxy / cilium (CNI)             │
└───────────────────────────────────────────────────────────┘
```

- **HA 组件**：etcd（奇数成员 HA）+ keepalived（VRRP VIP）+ haproxy（负载均衡 VIP:6443 → apiserver）+ apiserver/controller-manager/scheduler。
- **集群入口**：`make deploy INVENTORY=inventory/hosts.ini` → `playbooks/site.yml` → control-plane（tags `control-plane`）+ node（tags `node`）→ post_tasks 用 `kubectl apply` 下发 RBAC + CoreDNS（`run_once: true`）。

### k8s_master 是否应安装 k8s_node 组件

**默认 `k8s_topology: hybrid`（v1.21）：master 兼作 Node。** `control-plane` play 显式装配 `containerd`/`kubelet`/`kube-proxy`，kubelet 凭据由 PKI 权威机按 node 同一流程签发/分发，master 注册为 Node 且 `Ready`，带 `node-role.kubernetes.io/control-plane:NoSchedule` 污点与角色标签。业务隔离靠 **NoSchedule 污点**（CNI/CoreDNS 已容忍控制面污点），不带 toleration 的 Pod 不会落 master。

**`control-plane-only` 可选模式：master 非 Node。** 不装/不启 `kubelet`/`kube-proxy`/`containerd`，历史残留幂等 stop/disable；`kubectl get nodes` 不含 master。切换回 hybrid 前需注意：control-plane-only 切换后遗留的旧 master Node 对象不会被自动破坏性删除（已知遗留，见 `docs/usage.md`）。

## 查看集群状态

在任一 master 上执行（本项目把 `kubectl` 装在 `/usr/local/bin/kubectl`，kubeconfig 为 `/etc/kubernetes/admin.conf`）：

```bash
export KUBECONFIG=/etc/kubernetes/admin.conf
kubectl get nodes -o wide
kubectl get pods -A
kubectl -n kube-system get deploy,svc
kubectl get --raw /healthz           # 期望输出 ok
```

```bash
# 项目自带冒烟
KUBECONFIG=/etc/kubernetes/admin.conf make smoke-e2e
```

```bash
# 组件层
systemctl status etcd kube-apiserver kube-controller-manager kube-scheduler keepalived haproxy
systemctl is-active kubelet containerd
ETCDCTL_API=3 /usr/local/bin/etcdctl \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key \
  --endpoints=https://127.0.0.1:2379 endpoint health --cluster
```

排查异常 Pod（如 CoreDNS）：

```bash
kubectl -n kube-system describe pod -l k8s-app=kube-dns
kubectl -n kube-system logs -l k8s-app=kube-dns --previous
```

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

> **部署前置顺序（T038）**：`playbooks/site.yml` 只编排 `control-plane → node → taints`，
> **不再** `import_playbook: ssh-ca.yml`。若节点尚未配好 SSH CA 免密登录/免密 sudo，先用已有的
> root/管理员 SSH 登录 + `become` 执行 `ansible-playbook -i inventory/hosts.ini playbooks/ssh-ca.yml`；
> 之后再切回普通用户 `ansible_user` + `become` 跑 `playbooks/site.yml` / `make deploy`。
> `make deploy` 本身不要求 `ssh_ca_pubkey` 等 ssh-ca 变量；详见下文「SSH CA 免密登录与免密提权」。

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

### 加节点 API VIP 路由救急（T035）

新节点若 `ip route get k8s_vip` 显示**经网关（`via ...`）**，kubelet 无法 `reach k8s_vip` →
`Unable to register node ... Post .../api/v1/nodes ... i/o timeout`、`kubectl get node <新节点>` `NotFound`、
`add-node:verify` 一直 retry。`playbooks/add-node.yml` 在 **kubelet 之前**（`add-node:bootstrap→validate→cert` 之后、
`containerd`/`kubelet` 之前）自动救急，与 `playbooks/node.yml` 同口径：

- **仅当 `k8s_vip` 非空**且当前 `ip route get k8s_vip` 经网关（输出含 ` via `）时，
  在**本节点**执行 `ip route replace k8s_vip/32 dev k8s_vip_interface`（**只改本节点路由**，
  不触碰既有节点/控制面；跟随 keepalived 的 GARP 选举，VIP 迁移后仍可用）；
- `k8s_vip_interface` **可配置，默认 `ens192`**（与节点 VIP 所在网卡一致，**不硬编码 NIC**）；
- `ip route get k8s_vip` 只读、`failed_when: false`，失败不阻断；已直连（无 `via`）则跳过；
- **二次执行 `changed=0`**；**`--check` 零写入**（只读 `ip route get` 仍执行，`ip route replace` 带 `not ansible_check_mode`）。

```bash
# 手动救急（等价于 add-node 自动做的；只改本节点）：
ip route replace <k8s_vip>/32 dev <k8s_vip_interface>     # 如 ip route replace 10.0.0.100/32 dev ens192
ip route get <k8s_vip>                                    # 复核：不再经 ' via ' 网关，直连 dev <k8s_vip_interface>
# 变量覆盖：
ansible-playbook -i inventory/hosts.ini playbooks/add-node.yml -l k8s-node-02 -e k8s_vip_interface=ens160
```

> **端口口径澄清（本任务不改任何端口行为）**：kubelet 的 `kubelet_apiserver_url` 仍为
> `https://k8s_vip:k8s_apiserver_port`，**不会**切换到 haproxy；**`k8s_apiserver_port`（默认 `6443`）是真实 apiserver 端口**，
> 与 **`haproxy_port`（默认 `16443`，HA keepalived+haproxy 前端监听 `haproxy_lb_port`=`haproxy_port`，后端转发到
> `k8s_apiserver_port`）** 是两回事。VIP 路由救急**不改 `kubelet_apiserver_url` / `k8s_apiserver_port` / `haproxy_port` 口径**。
> 上述 `ip route replace` 只修正**到达 k8s_vip 的网络路由**，不改 kubelet 实际连接的地址/端口。

## 外部主机通过 k8s_vip 使用 kubectl（长期外部主机 + VIP）

> **本章只讲网络连通性前提与 kubeconfig 用法，不改任何集群行为。**
> **不改 `kubelet_apiserver_url` / `k8s_apiserver_port` / `haproxy_port`；不改 `admin.conf` 生成；不新增自动 `ip route replace` 给外部主机**
> （外部主机路由必须在外部主机或网络侧手工/由网络设备完成；T035 的自动救急只作用于 k8s 节点自身，见下）。

### 症状与定性

场景：把 k8s master 的 `/etc/kubernetes/admin.conf` 复制到**外部主机** `~/.kube/config`（kubeconfig 用法见下文），
在外部主机执行 `kubectl get node`，报：

```
couldn't get current server API group list: Get "https://k8s_vip:k8s_apiserver_port/api?timeout=32s": dial tcp k8s_vip:k8s_apiserver_port: i/o timeout
```

- **这是 kubectl 连不上 `server`（`k8s_vip` 不可达），不是 kubeconfig 证书/RBAC 问题。**
  请求已发出（`/api?timeout=32s`），失败在 **TCP 连接阶段**（`dial tcp ... i/o timeout`），**尚未进入 TLS 握手与鉴权**；
  `certificate-authority-data` / `client-key-data` / RBAC 不是首要排查点。
- 典型缺失的前提：外部主机到 `k8s_vip` 的路由不存在或经网关不通；`k8s_vip` 不在同二层；跨 VRF；firewall 未放行；
  VIP 所在网卡/端口未对外部主机暴露。

### server 口径（已核对，不要改）

- `k8s_vip`：keepalived VIP（`/32`，运行在 master `k8s_vip_interface` 上；默认 `k8s_vip=10.0.0.100`）；
  **VIP 只存在于集群 master 一侧，外部主机不自动可达**。
- `k8s_vip_interface`：VIP 所在 master 网卡（默认 `ens192`；**不硬编码 NIC**）。
- `k8s_apiserver_port`：**kube-apiserver 真实端口，默认 `k8s_apiserver_port=6443`**。
- `haproxy_port`：**HA haproxy 前端端口，默认 `haproxy_port=16443`**；`haproxy_port=16443` 与 `k8s_apiserver_port=6443` 是两回事（与 T035 澄清一致）：
  - haproxy HA：`k8s_vip:haproxy_port -> k8s-master-0X:k8s_apiserver_port`；
  - haproxy 只是前置 LB；**`admin.conf server=https://k8s_vip:k8s_apiserver_port`（`k8s_vip:6443`），不是 `haproxy_port`（`k8s_vip:16443`）**。
- `kubelet_apiserver_url=https://k8s_vip:k8s_apiserver_port`（`k8s_vip:6443`）；**本章不改 kubelet；不改 `kubelet_apiserver_url` / `k8s_apiserver_port` / `haproxy_port`；不改 `admin.conf` 生成**。
- 已核对事实：`k8s_vip=10.0.0.100`；`k8s_vip_interface=ens192`；`k8s_apiserver_port=6443`；`haproxy_port=16443`。

### TLS 与 kubeconfig（kubectl 默认校验 TLS）

- apiserver 证书 **SAN 含 `k8s_vip` + master IP/hostname**；**kubectl 默认校验 TLS**；**`certificate-authority-data` 来自 `admin.conf`**。
- **不要 `--insecure-skip-tls-verify`**；不要把 server 改成不在 TLS SAN 里的地址。
- kubeconfig `cluster=kubernetes`、`user=kubernetes-admin`、context `kubernetes-admin@kubernetes`（**不要假设 cluster 名，先 `kubectl config get-clusters`**；实际以输出为准）。
- **不泄露 `client-key-data`/`ca.key`/`kubelet.key`**：`admin.conf` 内嵌 `client-key-data`（`kubernetes-admin` 私钥）+ `certificate-authority-data`；
  **不提交 kubeconfig/`*.key`**；不外传；不要打印/复制私钥内容；外部主机 `~/.kube/config` 权限 `0600`；
  cluster CA 私钥 `/etc/kubernetes/pki/ca.key` **不**复制到外部主机。kubeconfig `certificate-authority-data` 是 CA 公钥证书，不是私钥，但仍不要外传 kubeconfig。

### 长期外部主机 + VIP 检查清单（网络前提，手工/网络侧）

长期外部主机（非 k8s 节点）想稳定用 `k8s_vip`，逐项确认；**本仓库不对外部主机自动执行 `ip route replace`**：

- [ ] **路由**：外部主机 `ip route get k8s_vip` 直连、**不经 `via` 网关**；缺失时手工 `ip route replace k8s_vip/32 dev k8s_vip_interface`
  （或等价静态路由/策略路由/网关配置；需 root），**跟随 keepalived VIP 迁移**；注意这与 T035 给 k8s 节点做的“只改本节点路由”不同，
  外部主机需在自身/网络侧配置。
- [ ] **同二层/网关/VRF**：外部主机与 master **同二层可达 `k8s_vip`**，或经网关可达且网关回程正确；**不跨 VRF/隔离网络**；
  keepalived VIP `/32` 在 master `k8s_vip_interface`；`ip route get k8s_vip` 经网关（`via ...`）通常不通 VIP。
- [ ] **firewall**：放行外部主机 -> `k8s_vip:k8s_apiserver_port`（6443）；如走 haproxy 放行 -> `k8s_vip:haproxy_port`（16443）；
  master 本地 firewall/SELinux 不挡；VIP 所在网卡放行。
- [ ] **暴露 VIP+端口**：`k8s_vip` 对外部主机可达；`k8s_apiserver_port`（6443）开放；可选 haproxy `haproxy_port`（16443）开放。
- [ ] **TLS SAN**：server 地址（`k8s_vip`，或降级时 master 名/IP）在 apiserver 证书 SAN 内；CA `certificate-authority-data` 与 `admin.conf` 一致。
- [ ] **kubeconfig 不泄露私钥**：见上；`client-key-data`/`ca.key`/`kubelet.key` 不外传/不入库；不提交 kubeconfig/`*.key`。

### k8s 节点 vs 外部主机（T035 不修外部主机）

- **k8s 节点（`[k8s_node]` / add-node）**：T035 `playbooks/add-node.yml` / `playbooks/node.yml` 在 kubelet 之前对**本节点**执行
  `ip route replace k8s_vip/32 dev k8s_vip_interface`（仅当 `k8s_vip` 非空且 `ip route get k8s_vip` 经网关；**`--check` 零写入；二次 `changed=0`**），
  让 kubelet 能连 `k8s_vip`；**只改该 k8s 节点路由，不触碰控制面/既有节点；kubelet_apiserver_url/k8s_apiserver_port/haproxy_port 口径不变**。
- **外部主机（非 k8s 节点）**：上述自动化**不运行、不会自动修复外部主机**；kubelet 口径不变；外部主机必须自行满足上方
  「长期外部主机 + VIP 检查清单」，或走下方降级。**不新增自动 `ip route replace` 给外部主机**（仅文档给出手工命令）。

### 可复制命令

**A. 在 k8s master 执行**（取 `admin.conf`、核对 server/TLS SAN/cluster 名、复制到外部主机；master 侧 kubectl 用 `/etc/kubernetes/admin.conf`；**不打印私钥**）：

```bash
# kubeconfig 来源与 server 口径（不泄露私钥；不要 cat 出 client-key-data/ca.key）
sudo grep -E 'server:' /etc/kubernetes/admin.conf
# 期望 server=https://k8s_vip:k8s_apiserver_port（如 https://10.0.0.100:6443）；kubelet_apiserver_url 同口径
kubectl --kubeconfig=/etc/kubernetes/admin.conf config get-clusters        # 不要假设 cluster=kubernetes
kubectl --kubeconfig=/etc/kubernetes/admin.conf config current-context     # 如 kubernetes-admin@kubernetes
kubectl --kubeconfig=/etc/kubernetes/admin.conf get node

# TLS SAN（apiserver 证书；只读，不打印私钥）
sudo openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -text | grep -A1 'Subject Alternative Name'
# 期望 SAN 含 k8s_vip（如 10.0.0.100）+ master IP/hostname

# 复制到外部主机 ~/.kube/config（在 k8s master 执行；<user>=外部主机用户；<ext-host>=外部主机）
# 仓库不提交 kubeconfig；admin.conf 含 client-key-data 私钥，安全通道传输、勿外传/勿入库；外部主机目标 0600
ssh <user>@<ext-host> 'mkdir -p ~/.kube'                          # 外部主机先建目录
scp /etc/kubernetes/admin.conf <user>@<ext-host>:~/.kube/config   # admin.conf 通常 root 可读：需读权限（常需 root/免密 sudo；此处手工运维命令）
ssh <user>@<ext-host> 'chmod 600 ~/.kube/config'                  # 外部主机 0600
```

**B. 在外部主机执行**（连通性 + kubectl；不改 kubelet/`admin.conf`；`kubectl config get-clusters` 等核对可在 k8s master 或外部主机执行）：

```bash
# 路由检查：直连、不经 ' via ' 网关
ip route get k8s_vip                                 # 期望直连 k8s_vip（如 10.0.0.100），不经网关
# 复核不再经 ' via ' 网关：ip route get k8s_vip

# 手工网络前提（只改本外部主机路由；不是本仓库自动化；不新增自动 ip route replace 给外部主机；需 root）：
# sudo ip route replace k8s_vip/32 dev k8s_vip_interface   # 如 sudo ip route replace 10.0.0.100/32 dev ens192
# ip route get k8s_vip                                    # 复核不再经 ' via ' 网关

# TCP/TLS 连通性（不要 --insecure-skip-tls-verify；CA 来自 admin.conf certificate-authority-data）
curl -v https://k8s_vip:k8s_apiserver_port/api         # 默认 https://k8s_vip:6443/api；i/o timeout=网络不可达
# 可选 haproxy 前端：curl https://k8s_vip:haproxy_port/api   # k8s_vip:16443 -> k8s-master-0X:6443

# kubeconfig 与 kubectl（server=https://k8s_vip:k8s_apiserver_port=k8s_vip:6443）
kubectl config get-clusters                            # 先取 cluster 名，不要假设 cluster=kubernetes
kubectl config current-context
kubectl get node                                       # 目标验证
kubectl get node -o wide
```

**C. 降级：`k8s_vip` 不可达 -> 指向单个 master（失去 VIP HA）**（外部主机执行；**仍不 `--insecure-skip-tls-verify`**；
master 名/IP 须在 apiserver 证书 SAN 内；**不改 `k8s_apiserver_port`/`haproxy_port` 口径**；`kubectl config set-cluster` 只改 server，不改 CA/私钥）：

```bash
CLUSTER=$(kubectl config get-clusters | grep -v '^NAME' | head -n1)   # 或 kubectl config get-clusters 手工取名；不要假设 cluster=kubernetes

# 直连 kube-apiserver（k8s_apiserver_port=6443；失去 VIP HA；单 master 故障即不可用）
kubectl config set-cluster "$CLUSTER" --server=https://k8s-master-01:6443
kubectl get node

# 或走 haproxy 前端端口 haproxy_port=16443（仍失去 VIP HA；须 haproxy 绑定/可达该地址+端口；须在 SAN 内）
kubectl config set-cluster "$CLUSTER" --server=https://k8s-master-01:16443
kubectl get node

# 不改 certificate-authority-data / client-key-data；不要 --insecure-skip-tls-verify
# VIP 恢复后改回：kubectl config set-cluster "$CLUSTER" --server=https://k8s_vip:k8s_apiserver_port
```

取 `admin.conf`/证书核对/复制到外部主机的命令**在 k8s master 执行**；降级 `kubectl config set-cluster` 在持有 kubeconfig 的外部主机执行。
**不要**：`--insecure-skip-tls-verify`；提交/外传 `~/.kube/config`、`admin.conf`、`*.key`（含 `client-key-data`/`ca.key`/`kubelet.key`）；把 server 改成不在 TLS SAN 里的地址。

## 升级

相邻 minor 升级；升级前自动备份 etcd 快照、证书与二进制。
控制面 `serial: 1` 逐台升级，再升级工作节点。

> **hybrid 拓扑（默认）**：master 也是 Node，`--limit k8s_master` 会同时升级 master 上的控制面与
> `kubelet`/`kube-proxy`。`kubectl get node` 的 `VERSION` 列是该节点 **kubelet** 版本，不是 apiserver 版本。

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

### 可选 drain/cordon（D23；默认关）

升级每个节点前可选执行 `kubectl cordon` + `kubectl drain`，升级成功后 `kubectl uncordon` 收尾。
默认 `upgrade_drain_cordon_enabled=false`，不改变现有 `serial: 1` 滚动、升级（backup→binaries→verify）、回滚行为；
仅 `upgrade_action=upgrade` 且 `upgrade_needed` 时触发；失败不吞掉（kubectl rc!=0 → play fail）；
uncordon 只在本节点升级成功后执行。回滚（`upgrade_action=rollback`）不触发。

```yaml
upgrade_drain_cordon_enabled: true
upgrade_drain_timeout: 120s          # kubectl drain --timeout
upgrade_drain_ignore_daemonsets: true
upgrade_drain_delete_emptydir_data: false   # 破坏性，默认关；空目录数据驱逐
upgrade_drain_force: false                  # 未管理 pod 强制驱逐，默认关
upgrade_drain_disable_eviction: false       # 绕过 PDB，默认关
upgrade_drain_grace_period: ""              # kubectl drain --grace-period=<秒>；空→不传
upgrade_drain_node_name: "{{ inventory_hostname }}"
upgrade_drain_kubectl: "{{ upgrade_kubectl }}"
upgrade_drain_kubeconfig: "{{ upgrade_kubeconfig }}"
```

```bash
ansible-playbook -i inventory/hosts.ini playbooks/upgrade.yml \
  -e upgrade_version=1.32.13 -e upgrade_drain_cordon_enabled=true \
  -e upgrade_drain_timeout=120s -e upgrade_drain_ignore_daemonsets=true --limit k8s_node
```

前置：节点名与 kubelet 注册名一致（或显式 `upgrade_drain_node_name`）；kubectl kubeconfig
（默认 `/etc/kubernetes/admin.conf`；worker 节点可指向本机可读 kubeconfig）；RBAC（cordon/drain/uncordon；
drain 需 pods + eviction + daemonsets 读取 + namespace pods 等）；PDB 兼容或显式放宽
`--force` / `--delete-emptydir-data` / `--disable-eviction` / `--ignore-daemonsets` / `--timeout`；
开启 drain 的集群建议先在维护窗口演练。详见 [真实多机生产验收清单](production-acceptance.md)。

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

## etcd 独立备份 / 恢复（T066）

独立于版本升级的 **etcd 快照备份 / 恢复入口**（playbook + make）。备份只读；恢复**破坏性**。

### etcd-backup（备份 + 验证）

```bash
# 最简：自动时间戳输出 /var/backups/kubernetes/etcd/etcd-snapshot-<UTC>.db（成员本地）
make etcd-backup INVENTORY=inventory/hosts.ini
# 显式输出路径
make etcd-backup INVENTORY=inventory/hosts.ini ETCD_BACKUP_OUTPUT=/var/backups/kubernetes/etcd/pre-upgrade.db
# 已存在：**不覆盖**；仅显式 ETCD_BACKUP_OVERWRITE=yes（或 -e etcd_backup_overwrite=yes）覆盖
make etcd-backup ETCD_BACKUP_OUTPUT=/var/backups/kubernetes/etcd/pre-upgrade.db ETCD_BACKUP_OVERWRITE=yes
# 直接 playbook（可用 EXTRA / -e）
ansible-playbook -i inventory/hosts.ini playbooks/etcd-backup.yml \
  -e etcd_backup_output_path=/var/backups/kubernetes/etcd/pre-upgrade.db
# 输出目录（自动名）：-e etcd_backup_output_dir=...
```

- 从 etcd 成员**本地** `etcdctl snapshot save`（任取一个成员；快照一致性由 etcd 保证）；
- `etcdctl snapshot status` 验证格式 + hash；非空；`.sha256`（`sha256sum -c <name>.sha256` 可复核；完整性非加密）；
- 输出路径 `etcd_backup_output_path`（显式）/ `etcd_backup_output_dir`（自动）；
- 父目录 `0700`；快照 `0600 root:root`；**快照含集群敏感数据，不入库**；保留/轮转/加密交给运维；
- TLS（默认 `etcd_tls_enabled=true`）：`etcd_backup_ca_file` / `etcd_backup_cert_file` / `etcd_backup_key_file`
  （默认 `/etc/etcd/pki/...`；可指向 kube `apiserver-etcd-client`）；`etcd_backup_endpoint`（默认 `https://127.0.0.1:2379`）；
- `etcd_backup_etcdctl`（默认 `/usr/local/bin/etcdctl`）；`etcd_backup_command_timeout`。

### etcd-restore（**破坏性**；受控 + 显式确认 + 维护窗口）

```bash
# 必须显式：RESTORE_CONFIRM=yes + ETCD_RESTORE_MAINTENANCE_WINDOW=yes（维护窗口）
# playbook 必须显式：etcd_restore_confirm=yes + etcd_restore_maintenance_window=yes
```

**单成员 `single-member`**（initial-cluster 只含一个 member）：

```bash
make etcd-restore \
  INVENTORY=inventory/hosts.ini \
  RESTORE_CONFIRM=yes \
  ETCD_RESTORE_MAINTENANCE_WINDOW=yes \
  ETCD_RESTORE_SNAPSHOT=/var/backups/kubernetes/etcd/pre-upgrade.db \
  ETCD_RESTORE_MODE=single-member
# 或：
ansible-playbook -i inventory/hosts.ini playbooks/etcd-restore.yml \
  -e etcd_restore_confirm=yes \
  -e etcd_restore_maintenance_window=yes \
  -e etcd_restore_mode=single-member \
  -e etcd_restore_snapshot=/var/backups/kubernetes/etcd/pre-upgrade.db
```

**多成员 `multi-member`**（**不得只恢复单个成员**）：每个成员提供**同一份快照副本**（同一 `etcd_restore_snapshot`
路径下放同一一致性快照；etcd member local）；**全部成员先全部停止 → 每个成员 `snapshot restore` 同一快照 →
全部启动**。要求 `etcd_restore_initial_cluster`（完整 `name=peer-url,...`）；成员数 == inventory `[etcd]`；
奇数 ≥3；`etcd_restore_cluster_token` 全成员一致；每成员 `etcd_restore_member_name` +
`etcd_restore_initial_advertise_peer_urls`（inventory per-host vars；须与 etcd unit + 原集群一致）。

```bash
make etcd-restore \
  RESTORE_CONFIRM=yes ETCD_RESTORE_MAINTENANCE_WINDOW=yes \
  ETCD_RESTORE_MODE=multi-member \
  ETCD_RESTORE_SNAPSHOT=/var/backups/kubernetes/etcd/shared.db \
  ETCD_RESTORE_INITIAL_CLUSTER='etcd1=https://10.0.0.11:2380,etcd2=https://10.0.0.12:2380,etcd3=https://10.0.0.13:2380' \
  ETCD_RESTORE_CLUSTER_TOKEN=k8s-etcd-cluster
# per member（inventory vars 或每主机传入）：
#   etcd_restore_member_name=etcdN
#   etcd_restore_initial_advertise_peer_urls=https://10.0.0.N:2380
```

**恢复会丢失快照之后的写入；恢复到快照时刻；只恢复同一集群的一致性快照；不跨版本/跨集群；先 `make etcd-backup`
保留当前数据。**

安全机制：

- 显式 `etcd_restore_confirm=yes`（make `RESTORE_CONFIRM=yes`）+ `etcd_restore_maintenance_window=yes`；
  `etcd_restore_mode=single-member | multi-member`；
- 停 `kube-apiserver` + `kube-controller-manager` + `kube-scheduler`（k8s_master）+ `etcd`（etcd members）；
- `etcdctl snapshot restore` → `<data_dir>.restore-<ts>`；校验 `member/snap/db`；
- 旧数据目录改名 `<data_dir>.pre-restore-<ts>`（**不删除**）；mv 换入；恢复 `etcd` user/group + `0700`；
  失败不吞掉、不吞覆盖；原目录在 `.pre-restore-*`；
- 若 `<snapshot>.sha256`（备份 `.sha256`；与 snapshot 同名 + `.sha256` 后缀）存在，恢复前 `sha256sum -c`；
- 启动 etcd + kube-apiserver + kube-controller-manager + kube-scheduler；
- `etcd_restore_data_dir`（默认 `etcd_member_data_dir`→repo per-host `etcd_data_dir`→`/var/lib/etcd`；
  单成员确认实际 member data dir；repo co-located 默认 `etcd_member_data_dir` 含 `/member`；multi-member 每成员各自 data dir）；
- `etcd_restore_root_prefix`（沙箱；生产空）；`etcd_restore_etcdctl`；`etcd_restore_etcd_service_name`；
- `etcd_restore_member_name` 须与 etcd unit `--name`；`etcd_restore_initial_advertise_peer_urls` 须与
  `--initial-advertise-peer-urls`；`etcd_restore_initial_cluster` 须与 `--initial-cluster`；
  `etcd_restore_cluster_token` 须与 `etcd_cluster_token` / `--initial-cluster-token`。

**验证**：`etcdctl endpoint health` + `kubectl get nodes` + `kubectl get pods -A` + CNI + DNS + T058–T065；
验证无误后**人工**清理 `.pre-restore-*` / `.restore-*`（不自动删除）。

### 真实多机生产验收

完整 checklist + 留痕模板：[`docs/production-acceptance.md`](production-acceptance.md) +
[`docs/harness/templates/production-acceptance.md`](harness/templates/production-acceptance.md)。
覆盖 deploy / add-node / upgrade / rollback / pki-renew / CNI 数据面 / DNS + T058–T066；
**所有真实多机项初始 `UNVERIFIED`；不声称未实测项通过**；真实验收后按模板 `PASS` / `FAIL` / `SKIPPED` + 证据 + 原因 + 签收。

## SSH CA 免密登录与免密提权

节点通过 SSH User CA 信任登录证书，运维用户用受控 `sudo` NOPASSWD 提权。**CA 私钥与用户私钥都不入库**：
`playbooks/ssh-ca.yml` 只安装节点信任、创建运维用户、写 sudoers，**不发证书**；用户证书由
`scripts/ssh_user_cert.sh` 用 CA 私钥签发，**CA 私钥只放在仓库外的安全路径**。

**顺序（T038）**：先用已有的 root/管理员 SSH + `become` 跑 `playbooks/ssh-ca.yml` 配好免密登录与
sudo，再用普通用户 `ansible_user` + `become` 跑 `playbooks/site.yml` / `make deploy`。
`ssh-ca.yml` 是独立前置入口，**不在 `site.yml` 中编排**；`make deploy` 不要求 `ssh_ca_pubkey` 变量。

### 从零开始：root/管理员引导一次

节点这时还没有 CA 信任，运维用户（默认 `zhangsan`）可能尚未创建，普通用户还无法免密登录，所以第一次
必须用**已有的 root/管理员 SSH**（密码或现成密钥）跑一次 `ssh-ca.yml`。密码只从**仓库外**传入：
**不要写进 `inventory/group_vars/all/main.yml`**（该文件被 git 跟踪），也不要把密码提交到仓库；
可用 `ansible-vault`、`-e @<仓库外文件>` 或交互 `--ask-pass`，临时文件用完即删。

```bash
# Makefile（推荐，密码交互输入，不入库）
make ssh-ca INVENTORY=inventory/hosts.ini BOOTSTRAP=root
# 只引导单台：
make ssh-ca INVENTORY=inventory/hosts.ini BOOTSTRAP=root LIMIT=k8s-node-02

# 或直接 ansible-playbook（仓库外凭据文件；chmod 600；用完删除）
#   ansible_user: root
#   ansible_password: <密码>
chmod 600 ~/.secrets/k8s-bootstrap.yml

ansible-playbook -i inventory/hosts.ini playbooks/ssh-ca.yml \
  -e @~/.secrets/k8s-bootstrap.yml -e ssh_ca_keygen=true
```

- `ssh_ca_keygen=true` 让 role 在**控制端**生成 CA 密钥对，默认路径 `<repo>/ssh_user_ca`
  （`ssh_ca_keygen_path` 可覆盖）：私钥 `0600`、公钥 `0644`；私钥**不上节点、不入库**
  （`.gitignore` 已覆盖 `/ssh_user_ca*`）。已有 CA 时跳过 keygen，改用 `ssh_ca_pubkey_file`/`ssh_ca_pubkey`。
- **keygen 会覆盖 CA 输入**：`ssh_ca_keygen=true` 时 role 强制把 `ssh_ca_pubkey_file` 设为
  `<ssh_ca_keygen_path>.pub`，**内联 `ssh_ca_pubkey` 完全失效**。要换外部 CA 或同时信任多把 CA，
  必须改回 `ssh_ca_keygen=false`（见「故障排查 · CA 轮换」）。
- 首跑期望 `failed=0 unreachable=0`；**再跑一次期望 `changed=0`**（幂等）：

```bash
ansible-playbook -i inventory/hosts.ini playbooks/ssh-ca.yml \
  -e @~/.secrets/k8s-bootstrap.yml -e ssh_ca_keygen=true
# 期望：changed=0 failed=0
```

### 验证免密登录与免密提权

```bash
# 1) 客户端出示 CA 证书、节点接受（应看到 ED25519-CERT）
ssh -v zhangsan@<node> true 2>&1 | grep -E 'ED25519-CERT|Server accepts key|Authenticated'

# 2) 节点上没有 authorized_keys —— 证明靠 CA 证书而非静态公钥
ssh zhangsan@<node> 'ls /home/zhangsan/.ssh/authorized_keys'   # 期望 No such file or directory

# 3) 免密提权
ssh zhangsan@<node> 'sudo -n id'                                # 期望 uid=0(root) ...

# 4) Ansible 批量连通（普通用户 + become）
ansible -i inventory/hosts.ini k8s_cluster -m ping              # 期望 4/4 pong
```

`ssh -v` 的期望关键行：`Offering public key: ... ED25519-CERT`、`Server accepts key: ... ED25519-CERT`、
`Authenticated to <node> ... using "publickey"`。节点侧可复核信任文件：

```bash
sudo sshd -T | grep -i trustedusercakeys   # 期望 /etc/ssh/trusted-user-ca-keys.pem
```

**分工**：`ssh-ca` role 只装信任、建用户、写 sudoers，**不发证书**——主要写
`/etc/ssh/trusted-user-ca-keys.pem`、`/etc/ssh/sshd_config.d/99-ssh-ca.conf`、`/etc/sudoers.d/zhangsan`；
`/etc/ssh/sshd_config` 缺少 `Include /etc/ssh/sshd_config.d/*.conf` 时会补上该行，启用 principals 时另写 principals 文件。
用户证书由 `scripts/ssh_user_cert.sh` 用 CA 私钥签发。

### 证书续签

证书到期前用同一命令**重签覆盖**即可；节点配置不变，无需改任何文件：

```bash
cd /opt/codes/k8s
bash scripts/ssh_user_cert.sh --ca-key ./ssh_user_ca \
  --pubkey ~/.ssh/id_ed25519.pub --principals zhangsan \
  --identity zhangsan@k8s-cluster --validity +30d
```

- 默认写到 `~/.ssh/id_ed25519-cert.pub`（OpenSSH 自动使用与私钥同名的 `-cert.pub`），覆盖旧证书即完成续期。
- 若用 `ssh_ca_keygen_path` 覆盖了路径（或使用外部 CA），把命令里的 `--ca-key` 换成对应私钥路径。
- 检查当前证书有效期与主体：

```bash
ssh-keygen -L -f ~/.ssh/id_ed25519-cert.pub | grep -E 'Valid|Principals'
```

- **过期症状**：`Permission denied (publickey,...)`，且 `ssh -v` 中不再出现 `Server accepts key`；重签后立即恢复。
- **续期节奏**：到期前重签；如 30 天证书每 2–3 周跑一次。`--validity` 用 `ssh-keygen -V` 格式
  （默认 `+8h`，常用 `+1d`/`+30d`）。
- **审计**：`--identity` 带日期或批次（如 `zhangsan@k8s-cluster-20261207`），便于在节点日志中定位签发批次。
- 签发脚本其余行为：缺输入 / CA 私钥不存在 / 用户公钥不存在 / `ssh-keygen` 不可用时 fail fast；证书权限 `0600`。

### 参考：CA 公钥来源与变量

默认 `ssh_ca_keygen: false`（缺 CA 公钥仍 fail fast，保持 T031 语义）。也可用外部已有 CA：

```yaml
# inventory/group_vars/all/main.yml（或 -e 覆盖）
ssh_ca_pubkey_file: "/secure/path/ssh_user_ca.pub"   # 推荐文件路径
# ssh_ca_pubkey: "ssh-ed25519 AAAA... k8s-user-ca"   # 或直接给公钥内容
ssh_ca_keygen_path: "/secure/path/ssh_user_ca"       # keygen 覆盖路径；默认 <项目根>/ssh_user_ca
# ssh_ca_keygen_bin: ssh-keygen                      # 缺 ssh-keygen 时 fail fast

ssh_ca_user: "ops"                                   # 运维用户；默认对齐 ansible_user
ssh_ca_user_manage: true
ssh_ca_sudoers_rule: "ops ALL=(ALL) NOPASSWD:ALL"    # 按需收窄
# ssh_ca_principals_file: "/etc/ssh/auth_principals/%u"
# ssh_ca_principals: ["ops", "k8s-admin"]            # 启用后节点只信任带指定 principal 的证书
```

```bash
# 外部已有 CA 时的示例：在安全机器生成，私钥离线保管
ssh-keygen -t ed25519 -N '' -f /secure/ssh_user_ca -C k8s-user-ca
# 私钥 /secure/ssh_user_ca（不入库、不上节点）；公钥 /secure/ssh_user_ca.pub 分发到控制端
```

keygen 语义：私钥 `0600` / 公钥 `0644`，已存在不覆盖；**公钥存在但私钥缺失时 fail fast，拒绝生成半套密钥**；
控制端缺 `ssh-keygen` 时 fail fast；私钥任务 `no_log: true`。开启 keygen 时 role 用
`<ssh_ca_keygen_path>.pub` 强制覆盖 `ssh_ca_pubkey_file`，内联 `ssh_ca_pubkey` 也随之失效；
keygen 只用于首次生成单向密钥对，**不做多 CA 信任合并**（多 CA/轮换见「故障排查 · CA 轮换」）。

关键变量（完整见 `docs/variables.md`）：`ssh_ca_pubkey`/`ssh_ca_pubkey_file`、
`ssh_ca_trusted_user_ca_keys_file`、`ssh_ca_principals_file`/`ssh_ca_principals`、
`ssh_ca_user`、`ssh_ca_sudoers_file`、`ssh_ca_sudoers_rule`。缺少 CA 公钥时 role 会 fail fast
并提示修复变量；sshd 配置写入前执行 `sshd -t` 校验，sudoers 使用 `visudo -cf` 校验。

### 故障排查

- **缺少 CA 公钥**：未开 keygen 且未给 `ssh_ca_pubkey`/`ssh_ca_pubkey_file` 时，role 在 `ssh-ca:preflight` fail fast 并提示修改变量。
- **控制端缺少 `ssh-keygen`**：keygen 开启时 fail fast；安装 `openssh-client/openssh`，或用 `ssh_ca_keygen_bin` 指定绝对路径。
- **公钥在、私钥没了**：拒绝生成**半套**密钥并 fail fast——换新 CA 或恢复私钥，不要复用残缺密钥对。
- **私钥在、公钥缺**：同样算**半套**，但 role 没有专门诊断——keygen 的断言只挡「公钥在、私钥缺」，
  反向会跳过生成，随后 chmod 公钥任务报通用的 file 错误；恢复公钥或改用新的 `ssh_ca_keygen_path` 后重试。
- **私钥泄露/误放**：CA 私钥不得入库、不得分发到节点；一旦怀疑泄露按轮换处理。
- **CA 轮换**（换新 CA，按顺序做）：
  - **必须 `ssh_ca_keygen=false`**：`ssh_ca_keygen=true` 只用于首次生成一对密钥，**不做信任合并**；
    它会把 `ssh_ca_pubkey_file` 强制覆盖成 `<ssh_ca_keygen_path>.pub`，内联 `ssh_ca_pubkey` 被完全忽略。
    开着 keygen 重跑 `ssh-ca.yml` 只是把旧 CA 公钥又写一遍（空操作），换新证书后会
    `Permission denied (publickey)`。
  - **过渡期同时信任**：`ssh_ca_keygen=false`，把**新旧两把 CA 公钥按行**写进 `ssh_ca_pubkey`（多行，每行一把），
    或写进同一个 `ssh_ca_pubkey_file`（文件内两行）；再跑 `playbooks/ssh-ca.yml`，节点同时信任新旧两把 CA。
  - **切到新 CA**：用新 CA 私钥签发用户证书，**先验证新证书能登录**，再移除旧 CA 公钥并重跑 role（`ssh -v` 出现 `Server accepts key`、
    `sudo -n id` 为 uid=0），节点只信任新 CA。
  - **退役旧 CA**：确认所有用户都已换发新证书、旧私钥无引用后再离线销毁；CA 私钥始终不入库、不上节点。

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

### 续签闭环（检查 -> 续签 -> 分发 -> 重启 -> 验证）

`pki` role 负责证书重签与按内容分发（权威机单一来源）；`make pki-renew` 以薄封装执行 `site.yml` 的 `pki,etcd,kube-apiserver,kube-controller-manager,kube-scheduler,kubelet,kube-proxy` tags，让证书消费角色同步刷新运行时证书/kubeconfig 并按需重启。

**执行前（维护窗口）**
- 备份：`/etc/kubernetes/pki` 与 etcd 数据目录（`/var/lib/etcd`，或 `k8s_etcd_data_dir`）；确认有回滚窗口。
- 选择维护窗口：续签/重启会滚动影响控制面与节点组件，避免业务高峰。

**1) 检查**
```bash
# 预警窗口默认 30 天（对应 pki_renew_before_seconds）
make pki-check PKI_DIR=/etc/kubernetes/pki PKI_WARN_DAYS=30
# 或：scripts/pki_cert_check.sh --dir /etc/kubernetes/pki --warn-days 30
```

**2) 续签 + 分发 + 组件收敛（推荐入口）**
```bash
# 普通续签：进入续期窗口/过期/损坏/不匹配/CA 重建时自动重签；未变更保持 changed=0
make pki-renew INVENTORY=inventory/hosts.ini

# SAN 变化/强制重签（破坏性，维护窗口）：显式 force_regen
make pki-renew INVENTORY=inventory/hosts.ini PKI_FORCE_REGEN=true
# 等价 ansible 命令（同样的 tags 闭环）
ansible-playbook -i inventory/hosts.ini playbooks/site.yml \
  --tags pki,etcd,kube-apiserver,kube-controller-manager,kube-scheduler,kubelet,kube-proxy \
  [-e pki_force_regen=true]
```

**分发/重启清单（按实际影响，幂等）**
- 分发（pki 单一来源，按内容一致才写入）：master 全量 PKI；node 仅 `ca.crt` + 本节点 kubelet 证书/私钥 + kube-proxy 证书/私钥。
- 权威机：证书变更时重载 `kube-apiserver`（证书文件直读）；其余组件由对应角色在同一 play 中刷新配置/kubeconfig 后按需重启。
- 其它 master（sync 发生时）：重载 `kube-apiserver`/`kube-controller-manager`/`kube-scheduler`/`etcd`/`kube-proxy`，以及 hybrid master 的 `kubelet`（服务存在才重启）。
- node（sync 发生时）：重载 `kubelet`/`kube-proxy`（服务存在才重启）。
- etcd 运行时证书由 `etcd` role 从 PKI 源复制到运行时目录，变更时触发滚动重启（受 etcd role 逻辑保护）。

**3) 验证**
```bash
make pki-check PKI_DIR=/etc/kubernetes/pki PKI_WARN_DAYS=30
kubectl get nodes -o wide
kubectl get --raw='/readyz?verbose'   # 控制面可达时
```

边界/注意事项：
- 仍有效且与私钥匹配的证书不会被覆盖；只有窗口内/过期/损坏/不匹配/CA 重建才重签。
- **SAN 集合变化不会自动触发重签**，必须显式 `pki_force_regen=true`（或删除旧证书）；例外：apiserver 证书若缺少 `k8s_vip`，role 会自动删除旧 apiserver 证书令其按当前 SAN 重签。
- CA 私钥仅在缺失或与证书不匹配时重建；CA 重建会连带重签其签发的 leaf（影响面大，务必备份并在维护窗口执行）。
- 强制重签可能造成组件短暂不可用；不要在生产高峰执行。
- 重启顺序建议：控制面先 `etcd`（逐实例/确认 quorum）再 `kube-apiserver`/`kube-controller-manager`/`kube-scheduler`，最后节点 `kubelet`/`kube-proxy`；`make pki-renew` 已按组件角色收敛，仍应在维护窗口滚动执行并逐步验证。
- `admin.conf` / `controller-manager.conf` / `scheduler.conf` / `kubelet.conf` / `kube-proxy.conf` 等 kubeconfig 由角色按证书内容渲染；续签后需一并刷新（`pki-renew` 已覆盖）。

## Secrets at-rest 加密（apiserver）

默认启用（`kube_apiserver_encryption_enabled: true`），apiserver 参数 `--encryption-provider-config` 指向 `kube_apiserver_encryption_config_path`（默认 `{{ kube_apiserver_config_dir }}/encryption-config.yaml`，即 `/etc/kubernetes/encryption-config.yaml`）。

- **密钥不入库**：首次非 `--check` 执行时在目标主机生成 32-byte base64 key 并持久化到 `kube_apiserver_encryption_key_file`（0600）；也可通过 `kube_apiserver_encryption_key` 显式注入（不要写入仓库）。
- **provider**：默认 `aescbc` + `identity` 兜底（兼容读取历史明文 Secret）。
- **启用/生效**：部署/收敛后 apiserver 会加载配置；对既有 Secret 执行重写才会落盘加密：`kubectl get secrets --all-namespaces -o json | kubectl replace -f -`（按维护窗口执行）。
- **轮换（多 key）**：用 `kube_apiserver_encryption_keys` 显式列出（**新 key 放首位**，旧 key 保留）：
  ```yaml
  kube_apiserver_encryption_keys:
    - { name: key2, secret: "<new base64 32-byte>" }
    - { name: key1, secret: "<old base64 32-byte>" }
  ```
  执行收敛 → 滚动重启 apiserver → 重写 secrets → 确认后从列表移除旧 key 再收敛。
- **回滚（identity 前置）**：设 `kube_apiserver_encryption_identity_first: true`（providers 变为 `identity` 在前、`aescbc` 保留可读旧数据）→ 重启 apiserver → 重写 secrets → 再设 `kube_apiserver_encryption_enabled: false`。**不要只把 provider 改成 identity 而后删掉 aescbc**（已加密数据将不可读）。
- **check mode**：若 key 文件尚不存在且未显式提供 key，`--check` 会 fail fast（避免生成不持久化密钥）。

## 审计日志（apiserver）

默认开启（`kube_apiserver_audit_enabled: true`）：role 渲染最小可用策略并给 apiserver 追加审计参数。

- **策略**：默认渲染到 `/etc/kubernetes/audit-policy.yaml`（`kube_apiserver_audit_policy_path`，0644）。默认规则：`/healthz*`/`/livez*`/`/readyz*`/`/version` 与未认证请求 `None`；`secrets`/`configmaps` 记录 `RequestResponse`；其余 `Metadata`。自定义时设 `kube_apiserver_audit_policy`（完整 `audit.k8s.io/v1` Policy YAML；非空即整体覆盖模板）。
- **日志位置**：`kube_apiserver_audit_log_path`（默认 `/var/log/kubernetes/kube-apiserver-audit.log`）；目录 `kube_apiserver_audit_log_dir`（默认 `/var/log/kubernetes`，0750 root），role 预建日志文件为 0600，apiserver 亦以 root 写入。
- **轮转**：`--audit-log-maxage`（天，`kube_apiserver_audit_log_maxage`，默认 30）、`--audit-log-maxsize`（MB，`..._maxsize`，默认 100）、`--audit-log-maxbackup`（保留个数，`..._maxbackup`，默认 10）；apiserver 自轮转，无需 logrotate。
- **关闭审计**：`kube_apiserver_audit_enabled: false` 收敛后不再追加任何审计 flag（已生成的 policy/日志文件保留，可手工清理）。
- **敏感数据**：默认策略会把 secrets/configmaps 的请求/响应体写入日志（仅 root 可读）；若不允许落盘敏感值，用 `kube_apiserver_audit_policy` 覆盖并把这两类资源改为 `level: Metadata`。
- **生效**：策略/参数变化由 handler 触发 `kube-apiserver` 重启。

## Admission / PodSecurity 基线（apiserver）

默认开启（`kube_apiserver_admission_config_enabled: true`），并在 `kube_apiserver_enable_admission_plugins` 中默认包含 `NodeRestriction,PodSecurity`（**保留 NodeRestriction**，可按需扩展/调整；禁用需显式覆盖列表）。

- **配置文件**：role 渲染 `{{ kube_apiserver_admission_config_path }}`（默认 `/etc/kubernetes/admission-config.yaml`，0644），apiserver 追加 `--admission-control-config-file` 指向该文件。
- **PodSecurity 默认（安全但兼容）**：`enforce/audit/warn` 级别默认均为 `baseline`，版本默认 `latest`（`kube_apiserver_pod_security_*` 可配；级别仅允许 `privileged|baseline|restricted`）。默认豁免命名空间 `kube-system`（`kube_apiserver_pod_security_exempt_namespaces`，避免系统组件被基线阻断），usernames/runtimeClasses 默认空可配。
- **关闭/调整**：`kube_apiserver_admission_config_enabled: false` 收敛后不再追加 `--admission-control-config-file`（已生成文件保留）；若要完全关闭 PodSecurity，请同步从 `kube_apiserver_enable_admission_plugins` 移除 `PodSecurity`。不建议移除 `NodeRestriction`。
- **生效**：配置变化由 handler 触发 `kube-apiserver` 重启；变更 enforce 级别可能阻断不合规 workload，建议先以 audit/warn 观察再收紧 enforce。

## 日志轮转与 systemd 资源护栏（可选，T065）

默认**保守、不改变现有服务行为**：资源护栏默认空（不渲染），journald/logrotate 默认关闭。

### systemd 资源护栏（各组件可配）
每个 systemd 管理组件（etcd/kube-apiserver/kube-controller-manager/kube-scheduler/kubelet/kube-proxy/containerd，以及 haproxy/keepalived drop-in）支持可选变量（默认空=不渲染）：
- `<prefix>_systemd_memory_max`（如 `"2G"`）
- `<prefix>_systemd_cpu_quota`（如 `"200%"`）
- `<prefix>_systemd_tasks_max`（如 `"4096"`；containerd 默认保持 `infinity` 以兼容现有行为）

示例（仅在需要时显式设置）：
```yaml
kube_apiserver_systemd_memory_max: "4G"
etcd_systemd_cpu_quota: "200%"
```
注意：值过严可能导致 OOM/CPU throttling；建议先观测再收紧。

### journald / logrotate（等价轮转，默认关闭）
role：`roles/logging`（**默认不接入 site.yml**，按需单独调用）。

- `logging_journald_enabled`（默认 `false`）：部署 journald drop-in 到 `{{ logging_journald_dropin_dir }}/{{ logging_journald_dropin_name }}`（默认 `/etc/systemd/journald.conf.d/99-k8s-logging.conf`）。保守默认值（启用时生效）：`SystemMaxUse=1G`、`SystemKeepFree=500M`、`RuntimeMaxUse=200M`、`MaxRetentionSec=7day`、`RateLimitIntervalSec=30s`、`RateLimitBurst=10000`。`logging_journald_restart_service` 默认 `false`（需显式开启才重启 systemd-journald）。
- `logging_logrotate_enabled`（默认 `false`）：部署 logrotate 配置到 `{{ logging_logrotate_dir }}/{{ logging_logrotate_name }}`（默认 `/etc/logrotate.d/k8s-components`）。保守默认：`daily`、`rotate 7`、`maxsize 100M`、`copytruncate`，默认路径 `/var/log/kubernetes/*.log`（`logging_logrotate_paths` 可配）。

启用示例（按需）：
```bash
ansible-playbook -i inventory/hosts.ini -e logging_journald_enabled=true playbooks/logging.yml
# 或将 role 加入你的 play；已部署集群也可单独跑上述入口。
```
> 说明：apiserver 审计日志已由 apiserver 自带 `--audit-log-maxage/maxsize/maxbackup` 轮转（见上文）；logrotate 适用于文件日志路径补充。

## kube-proxy 凭据（最小权限）

默认 `kube_proxy_kubeconfig_source_mode=embedded`：由 PKI 签发专用客户端证书（`CN=system:kube-proxy`，`O=system:node-proxier`）并渲染 kube-proxy kubeconfig（0600），不再默认使用 `admin.conf`。RBAC 由 `cluster-addons` 渲染 `ClusterRoleBinding/kube-proxy` 绑定内置 `system:node-proxier` ClusterRole。排障回退可显式设 `kube_proxy_kubeconfig_source_mode=source`（不建议生产）。

## CoreDNS 凭据（默认 in-cluster SA）

默认 `cluster_addons_coredns_kubernetes_endpoint=""`：CoreDNS 走 in-cluster ServiceAccount + ClusterRole（`roles/cluster-addons/templates/rbac.yaml.j2`），**不挂载 admin kubeconfig**，也不向 CoreDNS ConfigMap 渲染 admin 客户端证书。排障回退（默认关闭）可显式设置 `cluster_addons_coredns_kubernetes_endpoint: "https://<apiserver>:6443"`（如 `{{ cluster_addons_server }}`），此时才渲染并挂载受控 kubeconfig（kubernetes-ca + admin 凭据）用于远端 endpoint 访问；仅用于排障，不建议生产长期开启。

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
