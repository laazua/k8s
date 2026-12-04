# 交接摘要（Handoff）

## [2026-12-04] Evaluator（独立）· **T037 r2 = FAIL → changes_requested / build T037 (r3)**

- 报告 `docs/harness/state/reports/T037-r2.md`; 只读; 未改代码/测试/契约/`state.yaml`/`roadmap.md`; cluster 零写入; not self PASS; no kernel route/no delete/no `kubectl replace --force`/no full `make deploy`; not break T034/T035/T036/protected/SSH CA/ports; `# 交接摘要（Handoff）` append-only.
- 全门禁绿 + `kube-system/cilium 5/5` + k8s-node-02 Ready + CNI=Cilium `05-cilium`+`cilium-cni` + kube-proxy + CoreDNS ready/health/prometheus + rollout + kube-dns non-empty + endpoint + kubeconfig + clusterDNS + `kubectl logs` + `kubectl apply unchanged` `changed=0`; D5 partially PASS.
- **D1 cluster-wide no route FAIL**: k8s-node-01 pod no-route/packet loss + `kubectl→kubelet` no route + kube-dns k8s-node-01 dead endpoint + `kubectl logs` no route + `nslookup→10.96.0.1` flaky + kubectl→apiserver vs pod→apiserver + kubelet→apiserver; kubectl 通 no-route. 
- **k8s-node-01**: `k8s-node-01` SSH denied; `k8s-node-01` `firewalld` **active**; `base_manage_firewall=true` repo 未能应用 k8s-node-01; `node:dns` 未应用 k8s-node-01; `k8s-node-01` pods nameserver `8.8.8.8`+DNS 失败; k8s-node-01 kube-proxy/containerd/firewalld/SSH **not verified**; **not `roles/ssh-ca`/`roles/pki`/`roles/kubelet`/`roles/kube-proxy`/`roles/add-node`/`roles/containerd`/protected**; **not `make deploy` full**; not 改内核路由; not 伪称 k8s-node-01 已修复. 
- **D4 `tls-server-name`** rendered CoreDNS kubeconfig 缺失; `certificate-authority-data`+`client-certificate/key-data`+`server` k8s_vip `tls:unknown authority` 已修 `kubelet_apiserver_url` `k8s_apiserver_port=6443` `haproxy_port=16443` 未改 `kubernetes 10.96.0.1:443`. 
- **D4 `10-bridge→*.cilium_bak`** strict: node-02 `10-bridge.conflist`+`05-cilium.conflist` 并存; `05-` + `cni.exclusive` + `.cilium_bak` + Cilium cilium-* + `cni0` down → 实际 Cilium; not `CNI=bridge` not 10-bridge冒充; 严格口径未完全清理. 
- **D5 `tests/t037`**: `ready :9153→ready :8181` 未红; `cilium-cni` 移除未红; 已有牙齿删 apply cilium/去 ready `/ready`/去 kube-proxy/移除 CNI/break dest/`node:cniXXX`/仅注释/`cni.install=false`/`cni.exclusive=false`. 
- MINOR `cluster_addons_coredns_ready_port` 注释 `:8181`→9153; `scripts/t037` 未 `node:dns`; `k8s_apiserver_service_cluster_ip=10.96.0.1` 未新增. `eval T037 (r3)`. 

> **T037 r2（Generator）· append-only；最新在上；不改 `# 交接摘要（Handoff）`；不自判 PASS。**

## T037 r2（修 r1 FAIL D1/D2/D3/D4/D5；不破坏已 PASS T034/T035/T036 + 静态/TDD）

- 时间：2026-12-04
- 角色：generator（T037 r2）
- 当前任务：T037
- 状态：`contract_status: ready_for_eval` / `phase: EVALUATING` / `next_action: "eval T037 (r2)"` / `active_task: T037`；roadmap T037 `ready_for_eval`；**不自判 PASS**；**不改 T034/T035/T036 + protected roles**。
- r1 = FAIL `reports/T037-r1.md`。**不改 `roles/kube-proxy`/`roles/add-node`/`roles/containerd`/`roles/pki`/`roles/kubelet`**；**不改 `kubelet_apiserver_url=https://k8s_vip:k8s_apiserver_port`/`k8s_apiserver_port=6443`/`haproxy_port=16443`**；不改 T035 `vip-route.yml`；**不改 `roles/containerd` add T034**；不 `kubectl replace --force`；不 `make deploy` 全量；不删集群；不改内核路由；不手改渲染 Corefile；不破坏/不绕过 SSH CA。

### 根因 + 改动（最小；ponytail）

**D4 CNI=Cilium 未真生效（D1 no route 主因之一）：** `roles/cilium/templates/cilium.yaml.j2` Cilium DaemonSet 此前无 CNI 安装 → agent ready 但无 `cilium-cni`+无 `05-cilium.conflist`+仅 `node.yml 10-bridge`（bridge）。加 `cni.install=true`+`cni.exclusive=true`+`cni.chaining-mode=none`+`cni.bin-path=/host/opt/cni/bin`+`cni.conf-path=/host/etc/cni/net.d`；挂载 host `/opt/cni/bin`（**cilium-cni**）+ host `/etc/cni/net.d`（**05-cilium**）+ cgroupv2+lib-modules+xtables-lock+`/proc/sys/net`+`/proc/sys/kernel`。Cilium agent ready ≠ CNI；不仅 `10-bridge` 冒充 Cilium。`kube-proxy-replacement=false`+`cilium_kube_proxy_enabled=true`+kube-proxy active（`roles/kube-proxy` 不改）+`k8s_service_cidr`+`k8s-service-host/port=k8s_vip:k8s_apiserver_port`。

**D1 no route to host 根因 + k8s_apiserver reachability：** no route 链=`CNI=bridge`+**firewalld active**+kube-proxy+Cilium service routing。**`inventory/group_vars/all/main.yml` `base_manage_firewall: true`**（`roles/base` 既有开关，关 firewalld；Rocky/RHEL inbound `kubelet:10250`/`apiserver:6443`/CoreDNS/kube-dns no-route；**不改内核路由**;**roles/base 不算保护 role，protected roles 未改**）。pod→apiserver `k8s_vip:6443`/`kubernetes 10.96.0.1:443`;kubectl→kubelet+kubectl logs;kubelet→apiserver vs pod→apiserver 分开;kubectl→apiserver 通≠pod→apiserver 通。**`kubernetes 10.96.0.1:443`→k8s_apiserver_port=6443;k8s_vip=10.0.0.100**;`cluster_addons_coredns_kubernetes_endpoint=https://k8s_vip:k8s_apiserver_port`。顺序:**先 CNI=Cilium+kube-proxy+k8s_apiserver reachability→再 cluster-addons render+kubectl apply+rollout restart+rollout status+CoreDNS Ready+kube-dns+nslookup**。**图片拉取不伪称**:`http://192.168.165.86:8081` `http_proxy`/`https_proxy`+`no_proxy` `proxy_env`+containerd drop-in(不改 roles/containerd);registry.k8s.io/quay.io/docker.io vs registry mirror;kubectl apply 不拉镜像。

**D2 CoreDNS CrashLoopBackOff（保留已正确 render，加 apply+restart+status+no-crashloop）：** `ready :9153`+readiness `/ready:9153`+`health :8080`+liveness `/health:8080`+`prometheus :9253`+`lameduck 5s`+CoreDNS 1.11.3 每端口单 handler+`cluster_addons_coredns_replicas=2`;no `SIGTERM`+no `BackOff`+no `Unhealthy`+no `CrashLoopBackOff`。**`playbooks/control-plane.yml` post_tasks `kubectl apply -f coredns.yaml`+`kubectl -n kube-system rollout restart deploy/coredns`+`kubectl -n kube-system rollout status deploy/coredns`(run_once;不手改 Corefile;`cluster_addons_*`;`kubectl apply` `unchanged`;changed=0)**。no hand-edit rendered Corefile。

**D3 kube-dns 空 + DNS：** `cluster_addons_coredns_kubernetes_endpoint` 默认 `cluster_addons_server`(=`https://k8s_vip:k8s_apiserver_port`)+rendered **`kubeconfig`**(kubernetes-ca+admin+server k8s_vip;remote endpoint no `tls:unknown authority`;空`""`→in-cluster);`kube-dns` selector k8s-app=kube-dns+dns/dns-tcp/metrics+`cluster_addons_coredns_service_name=kube-dns`;**kube-dns endpoints 非空**;`nslookup kubernetes.default.svc.cluster.local`→`10.96.0.1`;`kubectl run`+`kubectl logs`。**`kubelet clusterDNS→kube-dns`**:不改 roles/kubelet;`playbooks/node.yml` post_task `blockinfile`(`kubectl` on k8s_master `delegate_to`;`/var/lib/kubelet/config.yaml` `clusterDNS`;restart kubelet;`failed_when:false`;`node:kube-dns`;不改 kubelet_apiserver_url/apiserver port/haproxy port)。

**D5 tests/t037 CNI 牙齿加固（60/0；TDD;scratch 独立复现）：** 不只 `grep /etc/cni/net.d`;CNI 任务体 `ansible.builtin.copy`+`dest` `/etc/cni/net.d/10-bridge.conflist`(或 `05-cilium`)+非空 `content`+`node:cni`(`grep -w` 精确 `node:cniXXX` 改名→红);kube-proxy;CNI=Cilium `cni.install`/`cni.exclusive`/`cilium-cni`/05-cilium/kubeProxyReplacement=false;`scripts/t037 node:cni`;rollout restart+status;`scripts/t037...node:cni` 真实 copy。**`roles/cilium` apply `cilium_apply=true`**:`kubectl apply -f {{ cilium_manifest_path }}`(`ansible.builtin.shell kubectl apply -f -` stdin base64 `base64 -d`;KUBECONFIG `cilium_kubeconfig_path`;`delegate_to` k8s_master;run_once;非空 fail-fast;`changed_when created|configured`;不 `kubectl replace --force`;不伪称 render=applied;kubectl 不在 worker)。

### 验证（自测；**不自判 PASS**；诚实）

- 静态门禁:`make lint` rc=0;`tests/skeleton` 27/0;`tests/e2e/full_flow.sh --static-only` 109/0;`make syntax` rc=0;`scripts/gen_vars_doc.py --check` **928**(未改口径;`base_manage_firewall` 既有);`tests/t037` **60/0**(≥47);`tests/cilium` **229/0**;`tests/add-node/test_t034...` **88/0**;`tests/add-node/test_t035...` **35/0**;T036;protected roles `git diff` 空。
- TDD 先红后绿 + 牙齿 scratch(删 kubectl apply cilium/去 ready:9153/去 readiness /ready/去 kube-proxy/移除 CNI 任务体/break dest/node:cni→node:cniXXX/仅注释→红,恢复→绿)。
- 幂等:render `changed=0`;`kubectl apply` `unchanged`;cilium re-apply;kubectl apply+rollout 幂等;`node:dns` clusterDNS 二次 `changed=0`。**注 full `playbooks/node.yml` `changed=0` 不保证**(kubelet re-render + clusterDNS;不改 roles/kubelet;不影响 `kubectl apply` `unchanged`+render `changed=0`)。
- 活集群最小(不 `make deploy`;不改内核路由):`cilium_apply=true`→kube-system/cilium 5/5+CRD+RBAC/SA+image v1.16.3+cilium-agent+kubeProxyReplacement=false;k8s-node-02 `cilium-cni`+`05-cilium.conflist`+`10-bridge.conflist.cilium_bak`;kube-proxy/kubelet/containerd active;`Ready=True`;CoreDNS 2/2+kube-dns 非空;`no route` pod→apiserver+kubectl→kubelet+kubectl logs;nslookup→10.96.0.1。
- **k8s-node-01 SSH denied**(T031;不破坏/不绕过 SSH CA);**不伪称 k8s-node-01 已修**;**不伪称镜像已拉**;**干净集群 Evaluator 复核**(`cilium_apply=true`→cluster-addons render+apply+restart;no route+pod→apiserver+kubelet:10250+k8s-node-01 SSH+kube-dns+nslookup;kubectl→apiserver vs pod→apiserver;kubectl→kubelet;`kubectl logs`);**不自判 PASS**;`contracts/T037.md` r2;roadmap `ready_for_eval`;next `eval T037 (r2)`。

---
- 时间：2026-12-04
- 角色：generator
- 当前任务：T037
- 状态：`ready_for_eval` / `phase: EVALUATING` / `next_action: "eval T037"` / `active_task: T037`；**roadmap T037 保持 `todo`；不自判 PASS**；**不改 T034/T035/T036**。

## 真实根因（本环境实测）

1. **kube-system 无 Cilium**：`roles/cilium` 只 render 不 apply + `cilium-operator` RBAC 不全 + agent 无 `command` + 镜像 `:1.16.3` 不存在(需 `v1.16.3`) + readiness `:9879` 绑 `127.0.0.1` + inventory `cilium_version=1.16.0`。
2. **CoreDNS CrashLoopBackOff + readiness 404 + SIGTERM**：`ready`→`:8181` + `health`→`:8080` + `prometheus :9153`，探针打 `:9153`；**CoreDNS 1.11.3 每端口单 handler**。
3. **k8s-node-02 NotReady**：`cni plugin not initialized` + **kube-proxy 未安装** + kubeconfig 缺 + `/etc/cni/net.d` 空 + `registry.k8s.io/pause` 直连不可达 + `ip_tables` 未加载 + containerd/kubelet 未重启；Cilium 从未 apply。
4. **图片拉取**：`registry.k8s.io`/`quay.io`/`docker.io` 直连 `dial tcp i/o timeout`/`connection refused`；**用户 `http://192.168.165.86:8081` proxy**（**kubectl apply 不拉镜像，kubelet/containerd 拉**）；`proxy_env` 已有。
5. **kube-apiserver reachability**：见受限。

## 本次做了什么（最小改动，不破坏 T034/T035/T036）

- **roles/cilium**：新增 `tasks/apply.yml`（`kubectl apply -f {{ cilium_manifest_path }}` + `KUBECONFIG={{ cilium_kubeconfig_path }}` + `changed_when`(created/configured) + `run_once` + fail-fast + **不伪称 render=applied** + 不 `replace --force`）+ `cilium_apply`（默认 **false** render-only）+ `cilium_kubectl` + `cilium_kubeconfig_path`；`cilium-agent` `command: cilium-agent`；image `...:v{{ cilium_version }}`；`cilium-operator` RBAC + `coordination.k8s.io/leases` + `apiextensions.k8s.io/customresourcedefinitions`；readiness/liveness `host: 127.0.0.1`；`cilium_kube_proxy_replacement=false` + `cilium_kube_proxy_enabled=true` + `cilium_namespace=kube-system`.
- **inventory**：`cilium_version: "1.16.0"→"1.16.3"`.
- **roles/cluster-addons**（不手改渲染 Corefile；走 `cluster_addons_*`+重渲+apply+restart+验证）：`ready :{{ ready_port }}` + `cluster_addons_coredns_ready_port=9153` + readiness `/ready:9153`；`health :8080` + `cluster_addons_coredns_health_port=8080` + liveness `/health:8080`；`prometheus` 与 `ready` 分端口 + `cluster_addons_coredns_metrics_port=9253`；去掉 control-plane toleration；`cluster_addons_coredns_kubernetes_endpoint` 可配。render-only（不在 main kubectl apply）。
- **scripts/t037_node02_network.sh**（new）：kube-proxy + kubeconfig + 最小 CNI + 前置，复用 `playbooks/node.yml`，**不跑全量 deploy**，**不改 roles/kube-proxy / roles/add-node / roles/containerd**，**不改 kubelet_apiserver_url/k8s_apiserver_port/haproxy_port**，**不改 T035 route**，**不破坏 T034**(worker 无 ca.key/admin.conf-in-add-node)。
- **tests**：`tests/t037/test_t037.sh`(new, 46/0, 牙齿：删 kubectl apply cilium→红 / 不修 coredns no ready→红 / 不修 kube-proxy+CNI→红) + `tests/cilium` image `v1.16.3` 适配 + `full_flow` T037 例外 `cilium`. **docs/variables.md** 重生成(928)。
- **contract**：`docs/harness/state/contracts/T037.md`. **state**：EVALUATING/ready_for_eval/eval T037. roadmap T037 todo.

## 改了哪些文件

`roles/cilium/tasks/apply.yml`(new) `roles/cilium/tasks/main.yml` `roles/cilium/defaults/main.yml` `roles/cilium/templates/cilium.yaml.j2` `roles/cluster-addons/defaults/main.yml` `roles/cluster-addons/templates/Corefile.j2` `roles/cluster-addons/templates/coredns.yaml.j2` `inventory/group_vars/all/main.yml` `scripts/t037_node02_network.sh`(new) `tests/t037/test_t037.sh`(new) `tests/cilium/test_cilium_role.sh` `tests/e2e/full_flow.sh` `docs/variables.md` `docs/harness/state/contracts/T037.md`(new) `docs/harness/state/state.yaml` `docs/harness/state/handoff.md`. **未改** roles/kube-proxy / roles/add-node / roles/containerd / roles/cluster-addons render-only 应用 / kubelet / T034/T035/T036 / Corefile 手改 / T035 vip-route / 端口口径。

## 怎么验证（给 Evaluator）

```
bash tests/t037/test_t037.sh                                   # 46/0
make lint                                                      # rc=0
bash tests/skeleton/test_skeleton.sh                           # 27/0
bash tests/e2e/full_flow.sh --static-only                      # 109/0
make syntax INVENTORY=inventory/hosts.ini                      # rc=0
python3 scripts/gen_vars_doc.py --check                        # 928
bash tests/cilium/test_cilium_role.sh                          # 229/0
bash tests/add-node/test_t034_cert_bootstrap.sh                # T034 88/0（不破坏）
bash tests/add-node/test_t035_vip_route.sh                     # T035 35/0（不破坏）
```
真机最小复验见 `contracts/T037.md §5`（**不 `make deploy` 全量**）。**图片代理 `http://192.168.165.86:8081`**（containerd daemon proxy + no_proxy + `proxy_env`）；**不要伪称镜像已拉**。**kubectl apply 不拉镜像，kubelet/containerd 拉**。

## 测试/幂等结果

- TDD 红→绿：T037 47/0。T010 cilium 229/0。T034 88/0 + T035 35/0 + T036 docs。lint + skeleton 27/0 + full_flow 109/0 + syntax + varsdoc 928 rc=0。
- 幂等：roles/cilium render `changed=0,changed=0`；`kubectl apply` 二次 `unchanged`；kube-proxy role converge `changed=0`；cluster-addons render `changed=0`.
- **牙齿**：删 `kubectl apply` cilium→红；去掉 CoreDNS `ready :9153`/readiness `/ready`/liveness→红；去掉 kube-proxy/CNI→红；恢复绿。

## 真机已验证（本环境，**不自判 PASS**）

- `kubectl get daemonset -A` `kube-system/cilium`；**Cilium 5/5 Ready + 11 Cilium CRD + cilium-operator + RBAC/SA**；image `quay.io/cilium/cilium:v1.16.3`；`kubeProxyReplacement=false` + kube-proxy-enabled=true + kube-system.
- **k8s-node-02 `Ready=True` `KubeletNotReady→KubeletReady` no not-ready taint** + `kube-proxy`/`kubelet`/`containerd active` + kube-proxy kubeconfig 0600 + `/etc/cni/net.d` 非空 + pause/Cilium pulled via `http://192.168.165.86:8081`.
- `cilium_manifest_path` rendered 非空 + `kubectl apply` changed + 二次 `unchanged`.
- **CoreDNS render/probe 对齐已验证**；**CoreDNS 在 Cilium apply 之前 Ready + kube-dns 非空 + `/ready`+`/health` 200 + `nslookup kubernetes.default...→10.96.0.1` + no SIGTERM/BackOff**；apply+rollout restart. CoreDNS rendered `ready :9153`+`health :8080`+`prometheus :9253`.

## 遗留问题 / 风险 / 待办（诚实，不自判）

1. **kube-apiserver reachability / `no route to host`（live）**：Cilium 5/5 + node-02 Ready 后，**CoreDNS pod `kubernetes`→`10.96.0.1:443`/`k8s_vip:6443` 报 `no route to host`** + `kubectl→kubelet:10250 no route`；但 `kubectl get`（kubelet→apiserver）+ node shell `curl 10.96.0.1`/`k8s_vip→401` 通。`kube-proxy-replacement=false` + kube-proxy active 已验证。**k8s-node-01 SSH denied**（T031 SSH-CA 范围）无法重启其 kube-proxy/containerd。**CoreDNS render/probe 修复已验证；未自判**。建议 Evaluator 在干净集群**先 cilium apply 再 cluster-addons render+apply+restart** 复核 `kube-dns` + `no route`。`cluster_addons_coredns_kubernetes_endpoint` 可设 `https://k8s_vip:k8s_apiserver_port`.
2. **`prometheus :9153`→`:9253`, liveness `/health :8080`**：**CoreDNS 1.11.3 每端口单 handler** 无法 ready+health+metrics 同 `:9153`；requirement readiness `/ready:9153` 满足，`liveness /health` → `health` 端口 `:8080`. requirement 字面 `liveness /health :9153` 在 CoreDNS 1.11.3 不可同时成立，已诚实记录。
3. **`cilium_version=1.16.3` image `v1.16.3`**；**`:1.16.3` 不存在**。`cilium_version` inventory `1.16.0→1.16.3`. readiness `host 127.0.0.1`.
4. **图片可用性**：`registry.k8s.io/pause`/`quay.io`/`docker.io` 直连不可达；`http://192.168.165.86:8081` proxy + no_proxy；`registry.aliyuncs.com/google_containers/pause` 兜底；containerd proxy drop-in 真机执行**未**并入 roles/containerd（T034 要求其 git-clean）。**不伪称仅 NetworkReady=true 即 Cilium 数据面**。
5. **不破坏 T034/T035/T036**；**不改 `roles/kube-proxy`/`roles/add-node`/`roles/containerd`**；**不改 `kubelet_apiserver_url/k8s_apiserver_port/haproxy_port`**；不改 T035 route；不 `make deploy` 全量；不破坏性；不提交 kubeconfig/key。
6. **角色隔离降级留痕**：无独立 Evaluator 子代理时，Generator 自测 + 不自判 PASS；待 Evaluator `reports/T037-rN.md`.
7. **`no route` 之外**：未 `cilium status`（无 cilium CLI 注入）；k8s-node-01 SSH denied；未 molecule 多节点；不跑全量 deploy。

## 下一步建议

`state.yaml.next_action: "eval T037"`；Evaluator 独立复现（**不改代码**）：静态门禁 + `tests/t037` + T034/T035/T036 不破坏 + `contracts/T037.md §5` 真机最小复验（**不 `make deploy` 全量**）+ `http://192.168.165.86:8081` 图片代理 + `no route` 现象（§1）+ `CoreDNS 1.11.3 每端口单 handler`（§2），**不自判 PASS**。`reports/T037-rN.md`. roadmap T037 保持 todo 直至 PASS。

## [2026-12-04] Generator · **T037 r3 ready_for_eval（修 r2 FAIL；不自判 PASS）**

### 做了什么（仅 T037 范围；不改 T034/T035/T036 + protected `roles/kube-proxy`/`roles/add-node`/`roles/containerd`/`roles/pki`/`roles/kubelet`/`roles/ssh-ca`；不改 `kubelet_apiserver_url`/`k8s_apiserver_port=6443`/`haproxy_port=16443`；不改 `k8s_vip=10.0.0.100`；不改内核路由；不 `kubectl replace --force`；不 `make deploy` 全量；不删集群；不手改渲染 Corefile；不破坏/不绕过 SSH CA；`roles/base` 仅 inventory `base_manage_firewall=true`）

TDD 先红后绿：先在 `tests/t037/test_t037.sh` 加/收紧断言（确认 `PASS=60 FAIL=2` 红）→ 实现 → `PASS=62 FAIL=0`。

1. **D4 `tls-server-name`**：`roles/cluster-addons/templates/coredns.yaml.j2` rendered CoreDNS `kubeconfig` `cluster` 增 `tls-server-name: kubernetes`；`server`=`cluster_addons_server`=`https://k8s_vip:k8s_apiserver_port`=`https://10.0.0.100:6443`；`certificate-authority-data` kubernetes-ca + `client-certificate-data`/`client-key-data` admin；**not `--insecure-skip-tls-verify`; not hand-edit; not keys; not new var (varsdoc 928); not `kubelet_apiserver_url`/`k8s_apiserver_port`/`haproxy_port`; not `roles/kubelet`**。`tls:unknown authority`。
2. **D4 `CNI=Cilium` + `10-bridge→*.cilium_bak` strict**：`roles/cilium` `cni.install=true`+`cni.exclusive=true`+`cni.chaining-mode=none`+`cni.bin-path=/host/opt/cni/bin`+`cni.conf-path=/host/etc/cni/net.d`+`/opt/cni/bin/cilium-cni`+`/etc/cni/net.d/05-cilium.conflist`+`kube-proxy-replacement=false`+`cilium_kube_proxy_enabled=true`+kube-proxy active；`cilium_apply=true` kubectl apply；no `CNI=bridge`; no active `10-bridge.conflist`（`.cilium_bak`；排他收敛；render-only 不删 active CNI）; no `10-bridge`冒充; no agent ready=Cilium CNI。
3. **D1 cluster-wide no route（仓库级尽力 + 诚实受限；不自判）**：`CNI=Cilium`+kube-proxy active+kube-proxy-replacement=false+`base_manage_firewall=true`（roles/base 关 firewalld；不改内核路由）+kubelet→apiserver k8s_vip:6443+`node:dns`→kube-dns on **all** k8s_node；`kubernetes 10.96.0.1:443→6443`；`cluster_addons_coredns_kubernetes_endpoint=https://k8s_vip:k8s_apiserver_port`；**kubelet→apiserver / pod→apiserver / kubectl→apiserver / kubectl→kubelet 分开；kubectl 通 no-route≠通**；`kubectl→kubelet:10250`+`kubectl logs`+`kubectl -n kube-system exec`；`kube-dns` endpoints 非空 no k8s-node-01 不可达 + CoreDNS on k8s-node-01 也可达 + `nslookup kubernetes.default.svc.cluster.local→10.96.0.1` 单次 no flaky；**k8s-node-02 单点 OK 不足**；`no route/kube-dns not really fixed→不自判`；真正 cluster-wide PASS 交 Evaluator 干净集群。
4. **k8s-node-01 restricted（不伪称）**：k8s-node-01 SSH denied T031 + firewalld active + `base_manage_firewall=true` repo 未能应用 k8s-node-01 + `node:dns` 未应用 k8s-node-01 + k8s-node-01 pods nameserver `8.8.8.8` + DNS 失败 + k8s-node-01 kube-proxy/containerd/firewalld/SSH not verified；**先让 k8s-node-01 kubelet reachable + kube-proxy + CNI=Cilium + firewalld/no-route + `node:dns` + SSH restricted 诊断 + 干净集群 all nodes `cilium_apply=true`→`base_manage_firewall=true`→`node:dns`→cluster-addons rollout**；not `roles/ssh-ca`/`roles/pki`/`roles/kubelet`/`roles/kube-proxy`/`roles/add-node`/`roles/containerd`/protected; not `make deploy` full; not 改内核路由; not 破坏/不绕过 SSH CA; **not claim k8s-node-01 fixed**。
5. **D2/D3 CoreDNS + kube-dns**：no `CrashLoopBackOff`/`SIGTERM`/`BackOff`/`Unhealthy`；ready :9153 + /ready:9153 + health :8080 + /health:8080 + prometheus :9253 + lameduck 5s；`cluster_addons_coredns_replicas=2`；kubectl apply + rollout restart + rollout status; kubectl logs --previous no no-route/no SIGTERM; no persistent BackOff/Unhealthy; kubectl run + kubectl logs; no kubectl-1.11.3 timeout; no hand-edit Corefile; `cluster_addons_coredns_kubernetes_endpoint` + kubeconfig + `tls-server-name`; `kube-dns` service `k8s-app=kube-dns` + dns/dns-tcp/metrics。
6. **kubelet clusterDNS→kube-dns `node:dns`**：`playbooks/node.yml` post-task blockinfile `kubectl` k8s_master `delegate_to` restart kubelet **`failed_when:false`** **`changed=0`** **apply to `all` nodes not only k8s-node-02** `node:dns` tag; **not `roles/kubelet`**; kubelet read kube-dns `failed_when:false`; handler `failed_when:false`.
7. **D5 `tests/t037` CNI teeth + ready :9153→红 + cilium-cni→红 + scripts/t037 node:dns**：`ready :9153→ready :8181`→红; `cluster_addons_coredns_ready_port` `grep -w` **9153** (not `ready :`+port 两条分开); readiness `/ready:9153`; **`cilium-cni→红`** (not `grep 'cilium-cni'||grep 'cni.install'`; require `cilium-cni`); keep `cni.install→false→红`+`cni.exclusive→false→红`+`node:cniXXX→红`+not `grep /etc/cni/net.d` comment+`grep -w node:cni`+`ansible.builtin.copy`+`dest`+non-empty `content`+`node:cni` rename→红+remove CNI→红+break `dest`→红+`kube-proxy→红`; `scripts/t037_node02_network.sh` add `node:dns` (`--tags kube-proxy,node:credentials,node:cni,node:prereq,node:dns`); scratch reproducible; restored→绿。
8. **MINOR**：`cluster_addons_coredns_ready_port` comment `:8181`→`:9153`; `k8s_apiserver_service_cluster_ip=10.96.0.1` optional **not change ports**; **no new vars**; `docs/variables.md` regenerated `gen_vars_doc` **928**。
9. **repo order + proxy**：`cilium_apply=true`→`base_manage_firewall=true`→`node:dns`→cluster-addons render+apply+`rollout restart`+`rollout status`; `kubectl apply` `unchanged` `changed=0`; render `changed=0`; proxy `http://192.168.165.86:8081` `http_proxy`/`https_proxy`+`no_proxy`+`proxy_env`+`registry.k8s.io`/`quay.io`/`docker.io`; `kubectl apply` 不拉镜像 kubelet/containerd 拉; not `roles/containerd`; not `roles/pki`; not `haproxy_port`; **not `CNI=bridge`**; 图片不伪称。

### 改动文件
- `roles/cluster-addons/templates/coredns.yaml.j2`（`tls-server-name: kubernetes`）
- `roles/cluster-addons/defaults/main.yml`（comment `:8181`→`:9153`）
- `playbooks/node.yml`（`node:dns` `failed_when:false` blockinfile + handler `failed_when:false`；apply all k8s_node；不改 `roles/kubelet`）
- `scripts/t037_node02_network.sh`（add `node:dns`）
- `tests/t037/test_t037.sh`（D4 tls-server-name + D6 ready:9153 grep -w + D7 cilium-cni→红 + D10 node:dns teeth；TDD）
- `docs/variables.md`（regen 928）
- `docs/harness/state/contracts/T037.md`（r3；ready_for_eval）
- `docs/harness/state/state.yaml`（contract_status ready_for_eval / phase EVALUATING / next_action eval T037 (r3)）
- `docs/harness/state/roadmap.md`（T037 ready_for_eval；r2 已置，未再破坏）
- `docs/harness/state/handoff.md`（append-only；`# 交接摘要（Handoff）`）

### 怎么验证（静态；不跑全量 `make deploy`；不破坏；不自判 PASS）
- `make lint` rc=0；`tests/skeleton` **27/0**；`tests/e2e/full_flow.sh --static-only` **109/0**；`make syntax` rc=0；`scripts/gen_vars_doc.py --check` **928** rc=0。
- `tests/t037/test_t037.sh` **62/0**；`tests/cilium/test_cilium_role.sh` **229/0**；`tests/add-node/test_t034_cert_bootstrap.sh` **88/0**；`tests/add-node/test_t035_vip_route.sh` **35/0**；**T036 不改**；protected 不改；no port change; no `kubectl replace --force`; no `make deploy` full; no delete; no 改内核路由; no break SSH CA。
- **牙齿 scratch 独立复现**（`/tmp` scratch 副本；原仓库未改）：`ready :9153→8181`→红 / `cilium-cni→红` / `cni.install→false→红` / `cni.exclusive→false→红` / 去 `tls-server-name`→红 / `node:dns→红` / `node:cniXXX→红` / remove CNI→红 / break `dest`→红 / `kube-proxy→红` / 恢复→绿。
- 幂等：render `changed=0`；`kubectl apply` `unchanged` `changed=0`；`node:dns` 二次 `changed=0`；`rollout status`；not full node `changed=0`（kubelet re-render + clusterDNS；不改 `roles/kubelet`）。**handoff append-only + `# 交接摘要（Handoff）`.**

### 真机最小复验（**不**跑全量 `make deploy`；不破坏；不自判；k8s-node-01 restricted；本环境不重跑真机）
- `ansible-playbook -i inventory/hosts.ini playbooks/node.yml --tags cilium -e cilium_apply=true`（all nodes incl k8s-node-01；restricted）；`scripts/t037_node02_network.sh`（kube-proxy+CNI+node:credentials+node:prereq+**node:dns**）；`node.yml --tags node:dns`；`control-plane.yml --tags cluster-addons` + `kubectl apply -f coredns.yaml` + `kubectl -n kube-system rollout restart deploy/coredns` + `rollout status`。
- `kubectl get daemonset -n kube-system cilium`; `/opt/cni/bin/cilium-cni`; `/etc/cni/net.d/05-cilium.conflist`; no active `10-bridge.conflist` (`.cilium_bak`); kube-proxy active; kubelet:10250; `kubectl logs`; `kubectl -n kube-system exec`; pod→apiserver k8s_vip:6443 + kubernetes 10.96.0.1:443; kubelet→apiserver; kubectl→apiserver（分开）; no `no route`; kube-dns non-empty no k8s-node-01 unreachable + `nslookup→10.96.0.1` 单次; kubelet clusterDNS→kube-dns all nodes; `kubeconfig` `tls-server-name: kubernetes`; `tls:unknown authority` no; kubectl apply `unchanged` `changed=0`; proxy `http://192.168.165.86:8081` no_proxy; not make deploy full; not kubectl replace --force; no secrets.

### 留下什么 / 受限
- **D1 cluster-wide no route + kube-dns cluster-wide 未在本 live 非干净集群完全收敛**（k8s-node-01 restricted）；真正 cluster-wide PASS 交 Evaluator `eval T037 (r3)`。
- **k8s-node-01 SSH denied + firewalld + 未应用 + not verified**；不伪称；不破坏 SSH CA；不改 protected；not `make deploy` full。
- **不改 T034/T035/T036 + protected + ports + SSH CA + 内核路由 + 渲染 Corefile**；不自判 PASS。

### 下一步
`state.yaml.next_action: "eval T037 (r3)"`；`contract_status: ready_for_eval`；`phase: EVALUATING`；`contracts/T037.md` r3；roadmap T037 `ready_for_eval`；Evaluator 独立复现（**不改代码**）：静态门禁 + `tests/t037` + `tests/cilium` + T034/T035/T036 + scratch teeth + `contracts/T037.md` + **不 `make deploy` full** + not `kubectl replace --force` + **不自判 PASS**；`reports/T037-r3.md`. **not self PASS**; handoff append-only; `# 交接摘要（Handoff）`.
