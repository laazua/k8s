# 交接摘要（Handoff）· T037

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

- TDD 红→绿：T037 46/0。T010 cilium 229/0。T034 88/0 + T035 35/0 + T036 docs。lint + skeleton 27/0 + full_flow 109/0 + syntax + varsdoc 928 rc=0。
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
