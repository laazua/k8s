# 真实多机生产验收清单（Production Acceptance Checklist）

> **状态：UNVERIFIED（未实测）。** 本文档是**真实多机生产验收清单 + 留痕规范**，不是证据本身。
> **不声称任何未实测项通过**：仓库静态测试 / lint / syntax / 沙箱渲染 **不等于** 真实多机验收；
> 每一项都必须在符合下述条件的真实多机环境实测，并按
> [`docs/harness/templates/production-acceptance.md`](harness/templates/production-acceptance.md)（留痕模板）
> 逐项记录 `UNVERIFIED | PASS | FAIL | SKIPPED` + 证据 + 原因 + 签收。初始状态一律 `UNVERIFIED`。

---

## 0. 适用范围 / 真实多机环境要求

本清单覆盖生产级核心路径：**deploy / add-node / upgrade / rollback / pki-renew / CNI 数据面 / DNS**，
以及本轮（v1.37 T058–T066）关键项：

- **T058** apiserver secrets at-rest 加密（`--encryption-provider-config`；aescbc + identity 兜底；密钥本地 0600；轮换）
- **T059** apiserver 审计日志与策略（audit-policy + audit-log maxage/maxsize/maxbackup；目录权限）
- **T060** kube-proxy 最小权限 kubeconfig（`system:kube-proxy`；不用 admin.conf；RBAC system:node-proxier）
- **T061** CoreDNS 去 admin 凭据（in-cluster ServiceAccount + ClusterRole；默认不挂载 admin.conf；回退开关默认关）
- **T062** apiserver `--kubelet-certificate-authority`（集群 CA；kubelet TLS 校验；kubelet 仍预签发证书 C39）
- **T063** 证书续签闭环（`make pki-renew`：检查→续签→分发→重启；etcd→apiserver→cm/scheduler→kubelet/kube-proxy；SAN 变化 `PKI_FORCE_REGEN=true`）
- **T064** PodSecurity / Admission 基线（NodeRestriction 保留；PodSecurity baseline/latest；kube-system 豁免；级别/版本可配；先 audit/warn）
- **T065** 日志轮转 + systemd 资源护栏（journald/logrotate 可选默认关；MemoryMax/CPUQuota/TasksMax；条件渲染不覆盖显式空）
- **T066** 升级可选 drain/cordon + 独立 etcd 备份/恢复 + 本验收清单

### 环境最低要求

- **真实多机**（multi-node 真机；非单机沙箱、非共享开发机执行破坏性变更）：
  - ≥3 控制面 `k8s_master`（高可用；VIP + haproxy/keepalived 或 kube-vip；apiserver 前置 LB）；
  - `etcd` 奇数成员 ≥3（默认与控制面同机或独立；与 inventory `[etcd]` 一致）；
  - ≥1 业务 `k8s_node` worker；业务只调度到 node；master `NoSchedule`；
  - hybrid（默认 master 兼作 Node）或 `k8s_topology=control-plane-only` 均可，但验收记录须声明；
- OS：RedHat 家族 + Debian 家族（一级）；`ansible_os_family` 分支；arch `amd64/arm64` 记录；
- CRI=containerd；CNI=Cilium（VXLAN 默认；kubeProxyReplacement 可配；kube-proxy 默认保留）；
- 普通用户 + 免密 SSH + 免密 sudo（`ansible_user`；play `become: true`）；**不** root 直连；
- `kubectl` 可用；`KUBECONFIG` 或 `/etc/kubernetes/admin.conf`；**不提交/外传** kubeconfig / `*.key` / 私钥 / token / 加密 key；
- 维护窗口；流量切走；业务已备份；PDB 兼容（若开启 drain）；容量足够重新调度；
- 回滚计划：etcd 备份 + PKI/kubeconfig/二进制备份 + 旧版本 + 回滚目标；
- 记录环境、版本、commit、操作者、时间、证据；**密钥不入留痕**。

### 全局门禁（真机前后）

```bash
git status --short                          # 不混入 T037 等无关脏件；不提交密钥
make lint                                   # yamllint + syntax（lint/syntax）
make syntax INVENTORY=inventory/hosts.ini
python3 scripts/gen_vars_doc.py --check     # vars-doc
bash tests/t058/test_t058_apiserver_encryption.sh
bash tests/t059/test_t059_apiserver_audit.sh
bash tests/t060/test_t060_kube_proxy_least_privilege.sh
bash tests/t061/*.sh 2>/dev/null || true   # 以实际 T061 测试名为准
bash tests/t063/test_t063_pki_renew_closure.sh
bash tests/t064/*.sh 2>/dev/null || true   # 以实际 T064 测试名为准
bash tests/t066/test_t066.sh
```

---

## 1. deploy（首次部署）

| # | 验收项 | 验证命令 | 期望输出 | 判定 |
| --- | --- | --- | --- | --- |
| deploy-1 | SSH CA + sudo 前置（可选但生产建议） | `make ssh-ca INVENTORY=inventory/hosts.ini` | SSH CA 公钥分发、运维用户 sudoers NOPASSWD；CA 私钥不入库/不上节点；rc=0 | ☐ UNVERIFIED |
| deploy-2 | 一条命令部署整个集群 | `make deploy INVENTORY=inventory/hosts.ini` | site.yml 控制面+工作节点；rc=0；幂等 re-run `changed=0`（明确例外除外） | ☐ UNVERIFIED |
| deploy-3 | 节点全部 Ready；业务只在 node | `kubectl get nodes -o wide` + `kubectl get pods -A -o wide` | master + node Ready；业务 pod `nodeSelector`/污点约束落 `k8s_node`；master `NoSchedule` | ☐ UNVERIFIED |
| deploy-4 | HA 控制面 + VIP | `kubectl cluster-info` + `kubectl -n kube-system get pods` + VIP `curl -k https://<k8s_vip>:16443/version`（或 haproxy 16443→6443 实际端口） | `gitVersion`；VIP 可达；haproxy/keepalived 就绪；etcd quorum；apiserver/cm/scheduler 在 master | ☐ UNVERIFIED |
| deploy-5 | 证书与加密基线（T058/T059/T062/T063/T064） | 见 §5 T058/T059/T062/T063/T064 | 全部子项判定；无私钥入库 | ☐ UNVERIFIED |

## 2. add-node（加节点）

```bash
# 新节点已加入 inventory [k8s_node]；SSH 免密 + sudo；网络/时间同步；不改 CNI/VIP（C33/C38）
make add-node INVENTORY=inventory/hosts.ini NODE=k8s-node-02
kubectl get node k8s-node-02 -o wide
kubectl drain k8s-node-02 --ignore-daemonsets --timeout=120s   # 可选：先验证 drain
kubectl uncordon k8s-node-02                                    # 验证后恢复调度
```

| # | 验收项 | 验证命令 | 期望输出 | 判定 |
| --- | --- | --- | --- | --- |
| add-node-1 | 新 worker 注册 + Ready + kubelet 版本 | `kubectl get node <node> -o wide` + `kubectl get node <node> -o jsonpath='{.status.nodeInfo.kubeletVersion}'` | node Ready；kubeletVersion 与集群 k8s_version 一致；containerd Ready | ☐ UNVERIFIED |
| add-node-2 | 不误伤其它主机 | `kubectl get nodes -o wide` + playbook `-l <node>` 确认 | `make add-node` 仅 `-l $(NODE)`；其它节点不变；无 CNI/VIP 变更 | ☐ UNVERIFIED |
| add-node-3 | kube-proxy / CNI 节点组件 | `kubectl -n kube-system get pods -o wide \| grep <node>` | kube-proxy + cilium 节点 pods Ready；T060 kube-proxy kubeconfig 0600；无 admin.conf 绑定 kube-proxy | ☐ UNVERIFIED |
| add-node-4 | 调度验证 | 部署测试 pod `nodeSelector` 到新 node | pod 在新 node Ready；跨节点流量（见 CNI 数据面） | ☐ UNVERIFIED |
| add-node-5 | 加节点后幂等 re-run | `make add-node NODE=<node>` | changed=0 或仅明确例外；不重复注册；不破坏已有节点 | ☐ UNVERIFIED |

## 3. upgrade（升级）

```bash
# 相邻 minor；先真实备份；维护窗口；serial: 1；可选 drain/cordon（D23 默认关）
make etcd-backup INVENTORY=inventory/hosts.ini ETCD_BACKUP_OUTPUT=/var/backups/kubernetes/etcd/pre-upgrade.db
# ansible-playbook -i inventory/hosts.ini playbooks/upgrade.yml -e upgrade_version=1.32.13 --limit k8s_master
# ansible-playbook -i inventory/hosts.ini playbooks/upgrade.yml -e upgrade_version=1.32.13 --limit k8s_node
# 可选 drain/cordon：-e upgrade_drain_cordon_enabled=true -e upgrade_drain_timeout=120s -e upgrade_drain_ignore_daemonsets=true
kubectl version
kubectl get nodes -o wide
kubectl get pods -A -o wide
```

| # | 验收项 | 验证命令 | 期望输出 | 判定 |
| --- | --- | --- | --- | --- |
| upgrade-1 | 升级前备份（etcd + PKI + kubeconfig + 旧二进制） | `make etcd-backup ...` + 查 upgrade backup dir `<upgrade_backup_root>/<ts>-<host>/` + `sha256sum -c SHA256SUMS` + `etcdctl snapshot status etcd-snapshot.db` | etcd snapshot 非空 + `snapshot status` rc=0；`sha256sum -c` 通过；MANIFEST；PKI/kubeconfig/旧二进制；`.sha256`（独立 etcd-backup） | ☐ UNVERIFIED |
| upgrade-2 | serial 滚动升级不中断可用性 | 观察 `kubectl get pods -A` + 业务探针 + `kubectl get events` | `serial: 1` 控制面→节点；单点失败中止；无整集群同时重启；无 VIP/端口变化 | ☐ UNVERIFIED |
| upgrade-3 | 可选 drain/cordon/uncordon（T066 / D23；默认关） | `-e upgrade_drain_cordon_enabled=true -e upgrade_drain_timeout=120s -e upgrade_drain_ignore_daemonsets=true` + `kubectl get node <n>` | 节点升级前 `kubectl cordon` + `kubectl drain`（`--timeout`/`--ignore-daemonsets` 可配；`--force`/`--delete-emptydir-data`/`--disable-eviction` 显式开启才用）；升级成功 `kubectl uncordon`；pods 重新调度；失败不吞掉；未开启时行为不变 | ☐ UNVERIFIED |
| upgrade-4 | 版本一致 + 节点 Ready | `kubectl version` + `kubectl get nodes -o wide` + `kubectl get node -o jsonpath=...kubeletVersion` | apiserver gitVersion + kubeletVersion == 目标 vX.Y.Z；全部 Ready；etcd health；scheduler/cm 正常 | ☐ UNVERIFIED |
| upgrade-5 | 幂等 re-run + T058–T065 不回退 | `ansible-playbook ... playbooks/upgrade.yml -e upgrade_version=X.Y.Z` re-run + `bash tests/t058..t065` | 已在目标 `changed=0`、不重复备份、不重启；加密/审计/kubelet-CA/kube-proxy/CoreDNS/PodSecurity/日志配置保留 | ☐ UNVERIFIED |
| upgrade-6 | CNI / DNS / 业务验证 | 见 §4 CNI 数据面 + §5 DNS + 业务 smoke | 无数据面/DNS 回归；CoreDNS/kube-proxy/Cilium ready | ☐ UNVERIFIED |

## 4. rollback（回滚）

```bash
# 回滚与升级同一 role；upgrade_action=rollback；必须指定 upgrade_rollback_dir；不假定 etcd 多成员默认可行
ansible-playbook -i inventory/hosts.ini playbooks/upgrade.yml \
  -e upgrade_action=rollback -e upgrade_version=1.31.0 -e upgrade_rollback_dir=<备份目录> \
  -e upgrade_rollback_etcd_member_name=etcd1 \
  -e upgrade_rollback_etcd_initial_peer_url=https://10.0.0.11:2380 \
  -e upgrade_rollback_etcd_initial_cluster='etcd1=https://10.0.0.11:2380,etcd2=https://10.0.0.12:2380,etcd3=https://10.0.0.13:2380' \
  --limit k8s_master
kubectl version && kubectl get nodes && kubectl get pods -A
```

| # | 验收项 | 验证命令 | 期望输出 | 判定 |
| --- | --- | --- | --- | --- |
| rollback-1 | 备份完整性前置 | `sha256sum -c SHA256SUMS --quiet` + `stat` + MANIFEST + `etcdctl snapshot status etcd-snapshot.db` | sha256 通过；snapshot 非空；MANIFEST 匹配版本/主机；不完整拒绝 | ☐ UNVERIFIED |
| rollback-2 | 停服 + etcd 恢复 | 查 `systemctl status kube-apiserver kube-controller-manager kube-scheduler etcd` + `.pre-rollback-*` | 相关服务停→启顺序；etcd `snapshot restore` → member/snap/db → 旧目录改名 `.pre-rollback-*`（不删除）→ 换入 → 属主/权限；失败不吞 | ☐ UNVERIFIED |
| rollback-3 | 单成员 / 多成员约束 | 单成员默认；多成员 `upgrade_rollback_etcd_member_name` + `upgrade_rollback_etcd_initial_peer_url` + `upgrade_rollback_etcd_initial_cluster` + `upgrade_rollback_etcd_data_dir` 显式 + 全员恢复同一快照 | 未显式 → 拒绝；多成员不得只恢复一个成员；member/peer/cluster 与快照/unit 一致 | ☐ UNVERIFIED |
| rollback-4 | 版本 + 集群恢复 | `kubectl version` + `kubectl get nodes` + `kubectl get pods -A` + `curl -k https://.../healthz` | 版本回旧；`/healthz` ok；etcd health；节点 Ready；业务 smoke；**数据边界**：恢复到快照时刻，快照之后的写入会丢失 | ☐ UNVERIFIED |
| rollback-5 | 无外部回归 | T058–T065 配置保留/恢复；CNI/DNS/业务验证 | encryption/audit/kubelet-CA/kube-proxy/CoreDNS/PodSecurity/logging 不因回滚丢失；CNI 数据面 + DNS | ☐ UNVERIFIED |

**独立 etcd 恢复**（不做完整版本回滚，仅 etcd 数据恢复）见 §7 T066-etcd-restore；破坏性，需 `RESTORE_CONFIRM=yes` + 维护窗口 + 单/多成员约束。

## 5. pki-renew（证书续签）

```bash
# 维护窗口；先 make etcd-backup；滚动顺序 etcd -> apiserver -> controller-manager/scheduler -> kubelet/kube-proxy
make pki-check                          # PKI_DIR/PKI_WARN_DAYS 可覆盖
make pki-renew                          # 检查->续签->分发->重启收敛；PKI_FORCE_REGEN=true 仅 SAN 变化显式
make pki-check
kubectl get nodes
kubectl get pods -A
```

| # | 验收项 | 验证命令 | 期望输出 | 判定 |
| --- | --- | --- | --- | --- |
| pki-renew-1 | 检查→续签→分发→重启闭环（T063） | `make pki-renew` + re-run + `make pki-check` | `pki-check` rc=0；证书到期窗口；受影响组件按清单分发+重启；幂等 re-run changed=0；etcd→apiserver→cm/scheduler→kubelet/kube-proxy 滚动 | ☐ UNVERIFIED |
| pki-renew-2 | kubelet 预签发模式保留（C39） | 检查 kubelet kubeconfig + `--kubelet-certificate-authority`（T062） | kubelet 证书续签分发重启；kubelet 不自动轮转；apiserver kubelet CA 校验仍开 | ☐ UNVERIFIED |
| pki-renew-3 | 服务恢复 + 数据面 | `kubectl get nodes -o wide` + `kubectl get pods -A` + CNI/DNS 子项 | 全部 Ready；无证书过期/认证错误；无 SAN 漂移（SAN 变化需 `PKI_FORCE_REGEN=true` + 维护窗口） | ☐ UNVERIFIED |
| pki-renew-4 | 无私钥入库 | `git status --short` + `git check-ignore *.key kubeconfig` + 审计 `find . -name '*.key'` | 私钥/kubeconfig/加密 key 不入库；留痕不含密钥；证书由 role 生成；维护窗口记录 | ☐ UNVERIFIED |

## 6. CNI 数据面（Cilium）

```bash
kubectl -n kube-system get pods -l k8s-app=cilium -o wide
kubectl -n kube-system exec ds/cilium -- cilium-dbg status            # 若镜像含 cilium-dbg；否则 cilium status
kubectl -n kube-system exec ds/cilium -- cilium-dbg connectivity test # 若镜像含；否则按 Cilium 文档连通性检查
# 基础数据面：两个 node 上跨节点 pod 互 ping + service 访问
kubectl run pod-a --image=busybox:1.36 --restart=Never -- sleep 3600   # 需可拉取镜像；或用已有测试镜像
kubectl run pod-b --image=busybox:1.36 --restart=Never -- sleep 3600
kubectl get pods -o wide
```

| # | 验收项 | 验证命令 | 期望输出 | 判定 |
| --- | --- | --- | --- | --- |
| cni-1 | Cilium daemonset + operator Ready | `kubectl -n kube-system get pods -o wide` | cilium + operator + (kube-proxy) ready；无 CrashLoop；日志无 fatal | ☐ UNVERIFIED |
| cni-2 | 节点间 pod-to-pod + service | 跨节点 ping pod IP；`kubectl expose` service + `wget`/`curl` | 双向通；service cluster IP 可达；无丢包；VXLAN 或 kubeProxyReplacement 模式与变量一致 | ☐ UNVERIFIED |
| cni-3 | 业务节点约束不破坏 | `kubectl get pods -A -o wide` | 业务 pods 在 k8s_node；Cilium/CoreDNS 系统 pods 带控制面容忍；C38 数据面收敛口径不变；VIP/端口/10.96.0.1:443→6443 不变 | ☐ UNVERIFIED |
| cni-4 | 升级/add-node 后数据面不回归 | add-node / upgrade 后重跑 cni-1..3 | 新节点加入后数据面通；升级后数据面通；无 kubeProxyReplacement/Cilium 漂移 | ☐ UNVERIFIED |

## 7. DNS（CoreDNS + 集群/外部解析）

```bash
kubectl -n kube-system get pods -l k8s-app=kube-dns -o wide
kubectl run dnstest --image=busybox:1.36 --restart=Never -- \
  sh -c 'nslookup kubernetes.default.svc.cluster.local; nslookup <your-service>.<namespace>.svc.cluster.local; nslookup example.com'
kubectl logs dnstest
kubectl delete pod dnstest
```

| # | 验收项 | 验证命令 | 期望输出 | 判定 |
| --- | --- | --- | --- | --- |
| dns-1 | CoreDNS ready + 系统 DNS | `kubectl -n kube-system get pods` + `kubectl -n kube-system logs -l k8s-app=kube-dns --tail=50` | CoreDNS ready；无上游报错；kube-dns service IP | ☐ UNVERIFIED |
| dns-2 | cluster DNS 解析 | `nslookup kubernetes.default.svc.cluster.local` | `kubernetes.default.svc.cluster.local` → `10.96.0.1`（或实际 service CIDR）；service DNS 解析 | ☐ UNVERIFIED |
| dns-3 | 外部 DNS 解析 | `nslookup example.com`（或内部域） | upstream 可达或明确离线例外；无 NXDOMAIN 异常 | ☐ UNVERIFIED |
| dns-4 | CoreDNS 最小权限（T061） | 检查 CoreDNS deployment volumes + SA + ClusterRole；受控回退 `cluster_addons_coredns_kubernetes_endpoint` 默认关 | 默认 in-cluster SA；**不挂载 admin.conf**；无 admin kubeconfig 引用；回退仅排障显式开启 | ☐ UNVERIFIED |
| dns-5 | 升级/add-node/pki-renew 后 DNS 不回归 | 重跑 dns-1..4 | DNS 继续可用；pki-renew 证书重启后 DNS 仍 ok；无 CNI 连带 | ☐ UNVERIFIED |

## 8. 本轮关键项 T058–T066（逐项真实验收）

### T058 · apiserver secrets at-rest 加密

```bash
# apiserver flag + 受管配置 + 密钥权限
grep -o -- '--encryption-provider-config=[^ ]*' /etc/systemd/system/kube-apiserver.service
stat -c '%a %U %G %n' /etc/kubernetes/encryption-config.yaml      # 0600；实际路径以 unit 为准
# 写 secret + etcd raw check
kubectl create secret generic t058-test -n default --from-literal=k=v
# etcd member local（endpoint/certs 按部署）：
# etcdctl get /registry/secrets/default/t058-test --prefix -w json  → value 应为 k8s:enc:aescbc:...，非明文
kubectl delete secret t058-test -n default
```

- 判定：apiserver `--encryption-provider-config`；config 0600 root；aescbc + identity fallback；密钥**不入库**；轮换/回滚文档；加密对新写生效、旧 identity 可读。
- 状态：UNVERIFIED。证据：flag 行、stat、etcd raw 输出（**勿含 secret 值**）、轮换 re-run。

### T059 · 审计日志与策略

```bash
grep -oE -- '--audit-policy-file=[^ ]*|--audit-log-path=[^ ]*|--audit-log-maxage=[^ ]*|--audit-log-maxsize=[^ ]*|--audit-log-maxbackup=[^ ]*' \
  /etc/systemd/system/kube-apiserver.service
stat -c '%a %U %G %n' /var/log/kubernetes /var/log/kubernetes/kube-apiserver-audit.log
kubectl get secrets -A >/dev/null    # 产生审计事件
tail -n 3 /var/log/kubernetes/kube-apiserver-audit.log | head -c 2000   # 确认格式；勿把敏感内容外传
```

- 判定：`--audit-policy-file` + `--audit-log-path` + maxage/maxsize/maxbackup 可配；policy 模板；目录权限受限；日志轮转；敏感信息不入留痕。
- 状态：UNVERIFIED。

### T060 · kube-proxy 最小权限 kubeconfig

```bash
grep -n 'kubeconfig' /etc/systemd/system/kube-proxy.service | head -3     # 指向 kube-proxy kubeconfig，非 admin.conf
stat -c '%a %U %G %n' /etc/kubernetes/kube-proxy.conf /var/lib/kube-proxy/*.conf 2>/dev/null || true
kubectl get clusterrolebinding -o wide | grep -i proxy                    # system:node-proxier → system:kube-proxy
```

- 判定：`system:kube-proxy` 专用证书/kubeconfig 0600；**不默认 admin.conf**；RBAC `system:node-proxier`；master/node 分发；回退开关默认关。
- 状态：UNVERIFIED。

### T061 · CoreDNS 去 admin 凭据

```bash
kubectl -n kube-system get deploy coredns -o yaml | grep -iE 'admin\.conf|kubeconfig|volumeMounts|volumes' -A3 | head -30
kubectl -n kube-system get sa coredns -o yaml | head -20
kubectl -n kube-system get clusterrolebinding -o wide | grep -iE 'coredns|dns' | head -5
```

- 判定：默认 in-cluster ServiceAccount + ClusterRole；**不挂载 admin kubeconfig**；无 admin.conf 引用；DNS 子项通过；回退开关默认关（仅排障）。
- 状态：UNVERIFIED。

### T062 · apiserver kubelet CA 显式校验

```bash
grep -o -- '--kubelet-certificate-authority=[^ ]*' /etc/systemd/system/kube-apiserver.service
# 期望指向集群 CA（如 /etc/kubernetes/pki/ca.crt）；kubectl logs / kubelet metrics 端点经 apiserver 访问正常
```

- 判定：`--kubelet-certificate-authority` 启用且指向集群 CA；kubelet server 证书由该 CA 签发；kubelet 预签发模式（C39）不变；校验失败可诊断。
- 状态：UNVERIFIED。

### T063 · pki-renew（见 §5）

- `make pki-check` + `make pki-renew` + re-run；闭环检查→续签→分发→重启；滚动顺序；SAN `PKI_FORCE_REGEN=true`；备份 + 维护窗口；无私钥入库。
- 状态：UNVERIFIED。

### T064 · PodSecurity / Admission 基线

```bash
grep -o -- '--enable-admission-plugins=[^ ]*' /etc/systemd/system/kube-apiserver.service
grep -o -- '--admission-control-config-file=[^ ]*' /etc/systemd/system/kube-apiserver.service
kubectl get namespaces kube-system -o jsonpath='{.metadata.labels}'     # 豁免命名空间核对
# audit/warn 观察或 baseline enforce 测试；先 kubectl apply 违规 pod 查看拒绝/warn
```

- 判定：NodeRestriction 保留；PodSecurity 启用；admission-config 受管；默认 baseline/latest + kube-system 豁免；enforce/audit/warn level + version 可配；收紧前 audit/warn；flag+config 同开关；无 CNI 冲突。
- 状态：UNVERIFIED。

### T065 · 日志轮转 + systemd 资源护栏

```bash
# journald / logrotate 可选（默认关）；systemd drop-in MemoryMax/CPUQuota/TasksMax 条件渲染
systemd-analyze cat-config systemd/journald.conf 2>/dev/null | head -20 || true
ls /etc/systemd/system/kube-apiserver.service.d/ 2>/dev/null || true
ls /etc/logrotate.d/ 2>/dev/null | head -20 || true
journalctl -u kube-apiserver --since '10 min ago' >/dev/null && echo journald-ok
```

- 判定：可选 journald/logrotate + 资源护栏；默认保守不破坏；空/null 不输出；显式值覆盖；containerd `TasksMax` infinity 兜底；组件单元仅追加；docs 对应；无真实 systemd 即保持 UNVERIFIED。
- 状态：UNVERIFIED。

### T066 · 升级 drain/cordon + etcd 备份/恢复 + 本验收清单

**升级 drain/cordon**（见 §3 upgrade-3）：`upgrade_drain_cordon_enabled`（默认关）；cordon→drain→…→uncordon；`upgrade_drain_timeout`；`upgrade_drain_ignore_daemonsets`；其它参数；serial/升级/回滚不变；失败不吞。

**etcd-backup（独立）**：

```bash
make etcd-backup INVENTORY=inventory/hosts.ini ETCD_BACKUP_OUTPUT=/var/backups/kubernetes/etcd/prod.db
# 或 ansible-playbook -i inventory/hosts.ini playbooks/etcd-backup.yml -e etcd_backup_output_path=...
# 已存在拒绝；ETCD_BACKUP_OVERWRITE=yes / -e etcd_backup_overwrite=yes 仅显式覆盖
```

- `etcdctl snapshot save`（成员本地）+ `etcdctl snapshot status`；非空；`.sha256`；0600/0700；输出路径；多成员任取一个成员的一致性快照；**不入库**；保留/轮转。

**etcd-restore（独立，破坏性）**：

```bash
# 维护窗口；显式确认；单成员
make etcd-restore \
  INVENTORY=inventory/hosts.ini \
  RESTORE_CONFIRM=yes \
  ETCD_RESTORE_MAINTENANCE_WINDOW=yes \
  ETCD_RESTORE_SNAPSHOT=/var/backups/kubernetes/etcd/prod.db \
  ETCD_RESTORE_MODE=single-member

# 多成员：每个成员同一路径放同一份快照副本；全员先停 + 全员 restore + 全员启动
#   ETCD_RESTORE_MODE=multi-member
#   ETCD_RESTORE_INITIAL_CLUSTER='etcd1=https://10.0.0.11:2380,etcd2=https://10.0.0.12:2380,etcd3=https://10.0.0.13:2380'
#   ETCD_RESTORE_CLUSTER_TOKEN=k8s-etcd-cluster
#   per member inventory vars：etcd_restore_member_name=etcdN；etcd_restore_initial_advertise_peer_urls=https://10.0.0.N:2380
#   或 ansible-playbook ... -e etcd_restore_confirm=yes -e etcd_restore_maintenance_window=yes -e etcd_restore_mode=multi-member ...
```

- 要求 `RESTORE_CONFIRM=yes` + `etcd_restore_confirm=yes`；维护窗口 `etcd_restore_maintenance_window=yes`；
- `etcd_restore_mode=single-member | multi-member`；
- 单成员：initial-cluster 单 member；member/peer/token 与 etcd unit + 原集群一致；
- 多成员：`etcd_restore_initial_cluster` 完整 name=peer-url 列表；成员数==inventory[etcd]；奇数≥3；cluster-token 全员一致；
  per-member name + peer-url；每个成员提供同一份快照；**不得只恢复单个成员**；
- 停 `kube-apiserver` + `kube-controller-manager` + `kube-scheduler` + `etcd`；全员先停；
- `etcdctl snapshot restore` → `member/snap/db` → 旧目录 `<data_dir>.pre-restore-<ts>` **改名保留不删**；
  → `<data_dir>.restore-<ts>` → mv 换入 → `etcd:etcd` 0700；失败不吞、不吞覆盖；
- 启动 etcd + kube-apiserver + kube-controller-manager + kube-scheduler；
- 恢复到**快照时刻；快照之后的写入会丢失**；只恢复同一集群一致性快照；不跨版本/跨集群；
- 验证：`etcdctl endpoint health` + `kubectl get nodes` + `kubectl get pods -A` + CNI + DNS + T058–T065；
- 验证无误后人工清理 `.pre-restore-*` / `.restore-*`；**不自动删除**。

状态：UNVERIFIED。

---

## 9. 留痕

按 [`docs/harness/templates/production-acceptance.md`](harness/templates/production-acceptance.md) 留痕；
每项 `UNVERIFIED | PASS | FAIL | SKIPPED` + 命令 + 实际输出摘要 + 期望 + 证据 + `SKIPPED/FAIL` 原因 + 操作者 + 复核 + 签收 + 日期。
**不声称未实测项通过；不留存密钥/私钥/kubeconfig/加密 key；不改 `docs/harness/state/reports/*`。**
