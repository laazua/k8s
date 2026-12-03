# role · add-node

把一台**未初始化的新 worker** 加入既有集群：只消费既有集群 CA 签发本节点 kubelet 证书，
再用 `containerd` + `kubelet` role 幂等收敛节点运行时，最后在控制端读回注册结果。

真机入口：`playbooks/add-node.yml`（`hosts: k8s_node`、`serial: 1`、tags `add-node`）。

## 职责

1. **fail-fast**（落盘前）：目标主机必须属于 `add_node_target_group`（默认 `k8s_node`），
   且不得命中 `add_node_forbidden_groups`（默认 `k8s_master` / `etcd`）；集群 CA 证书必须存在；
   `sign` 模式要求 **PKI 权威机**（`add_node_pki_authority`，默认 `[k8s_master]` 首台）上既有
   CA 证书+私钥、`preissued` 模式要求已分发 kubelet 证书；kubelet 与集群 minor
   版本兼容；`verify` 开启时控制端 kubeconfig/kubectl 可用。**权威机 CA 缺失 → fail fast，不落新证书，不重建 CA。**
2. **只签发、不建 CA**（C24/A27/D14）：`add-node:bootstrap` **先于 `add-node:validate`**
   从权威机取得既有 `ca.crt`（`delegate_to`，只读 + 签发；`apply` 继承 become；**不复制 CA 私钥到 worker**）；
   `sign` 模式用 `pki` 的 `tasks_from: cert` + `apply: delegate_to=<authority>` **由权威机用既有 CA 签发本节点证书**
   （`CN=system:node:<node>`、`O=system:nodes`、eku=`serverAuth,clientAuth`、SAN=节点名+IP+localhost+127.0.0.1+extras），
   显式传 `pki_ca_rebuilt={kubernetes:false}`；签后把 kubelet cert/key 分发到目标、清理权威机暂存；
   签发前后比对权威机 CA 证书/私钥 + 节点 CA sha256，任何变化即失败；**worker 不落 `ca.key`**。
3. **幂等（内容级）**：首跑把 CA/证书/私钥的 sha256 记录到 `<pki>/kubelet/<node>.state`；重跑以
   「记录哈希 + 链验证 + CN/O + `openssl -checkend`」判定 unchanged（不是「文件存在」短路）。
   记录与当前 leaf 证书不一致 / 证书失效 → 用既有 CA **重新签发（自愈）**；节点上的 CA 与记录
   不一致 → **显式失败 rc≠0**（绝不重建/替换 CA；从控制面重新分发正确 CA）。
   `containerd`/`kubelet` 产物走内容比较，重复执行 `changed=0` 且不重启 kubelet。
4. **最小权限**：worker 只持有 kubelet 身份；verify 在控制端用 `admin.conf` 读回，
   并断言节点上没有 `admin.conf`。
5. **零影响**：不触碰既有控制面/既有节点的任何文件或进程；不重建 CA。

## 目录与文件

| 路径 | 说明 |
| --- | --- |
| `tasks/bootstrap.yml` | 先于 validate：从 PKI 权威机取得既有 CA（不建 CA；不落 ca.key；check 零写入） |
| `tasks/validate.yml` | 分组/CA/证书模式/版本/verify 前置校验（只读） |
| `tasks/cert.yml` | 权威机签发本节点证书 + 分发 + CA 哈希反证（不建 CA；不落 ca.key） |
| `tasks/verify.yml` | 控制端读回 node/Ready/reason + 权限与最小权限断言 |
| `tasks/main.yml` | 入口与 tags（`add-node:bootstrap` / `add-node:validate` / `add-node:cert`） |

## 关键变量

| 变量 | 默认 | 说明 |
| --- | --- | --- |
| `add_node_root_prefix` | `""` | 沙箱前缀（生产留空） |
| `add_node_target_group` | `k8s_node` | 允许执行加节点的分组 |
| `add_node_forbidden_groups` | `[k8s_master, etcd]` | 禁止分组（防误把控制面当新节点） |
| `add_node_cert_mode` | `sign` | `sign`（权威机用既有 CA 签发后分发）/ `preissued`（只校验已分发证书；不要求权威机） |
| `add_node_ca_cert` | `<pki>/ca.crt` | 节点既有集群 CA（sign 模式本应已由 bootstrap 从权威机安装） |
| `add_node_pki_authority` | `[k8s_master]` 首台 | PKI 权威机（只读 CA + 签发；**不落 ca.key 到 worker**） |
| `add_node_authority_ca_cert` / `add_node_authority_ca_key` | `<authority-pki>/ca.crt` / `ca.key` | 权威机既有 CA（**只读，不复制 key**） |
| `add_node_authority_pki_dir` | `/etc/kubernetes/pki` | 权威机集群 PKI 目录 |
| `add_node_kubelet_extra_sans` | `[]` | kubelet 证书额外 SAN |
| `add_node_cert_state_file` | `<pki>/kubelet/<node>.state` | 首跑写入的 CA/证书/私钥内容哈希（幂等基线） |
| `add_node_kubelet_cert` / `_key` | `<pki>/kubelet/<node>.crt` / `.key` | 本节点 kubelet 证书 |
| `add_node_cluster_version` | `k8s_version` | 集群版本（minor 兼容判定） |
| `add_node_kubelet_version` | `kubelet_version` | 目标 kubelet 版本 |
| `add_node_allow_minor_skew` | `0` | 允许的 minor 偏差 |
| `add_node_verify_registration` | `true` | 是否在控制端读回注册结果 |
| `add_node_verify_kubeconfig` | `/etc/kubernetes/admin.conf` | 控制端 kubeconfig |
| `add_node_verify_kubectl` | `/usr/local/bin/kubectl` | 控制端 kubectl |
| `add_node_verify_retries` / `_delay` | `60` / `2` | 等待节点注册的重试 |
| `add_node_manage_host` | `true` | 是否执行 `base` 主机级准备（沙箱可关） |

## 用法（真机）

```bash
cp inventory/hosts.example inventory/hosts.yml     # 把新节点填进 [k8s_node]
ansible-playbook -i inventory/hosts.yml playbooks/add-node.yml -l <new-node>
# 新节点无 CA/kubelet 凭据也可单命令加入（默认 sign：权威机签发）；worker 不落 ca.key
# 运维预分发路径（不要求权威机签发）：-e add_node_cert_mode=preissued
kubectl get node <new-node> -o wide
```

重复执行同一命令应 `changed=0` 且不重启 kubelet；`--check` 对 add-node 自身的判定
（分组/CA/版本/证书状态记录/链验证）与 `verify` 的读回真实执行（`containerd`/`kubelet` 的写任务、
证书签发与状态记录写入在 check 模式跳过）。
