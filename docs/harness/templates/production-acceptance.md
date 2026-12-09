# Production acceptance · 留痕模板 · {{TASK_ID}}

> 真实多机生产验收留痕。**不声称未实测项通过**；初始状态一律 `UNVERIFIED`。
> **不记录**密钥/私钥/kubeconfig/加密 key/token/secret 内容；证据只放命令输出摘要/链接/截图路径（脱敏）。
> Checklist 见 `docs/production-acceptance.md`。不写 `docs/harness/state/reports/*`（评估归 Evaluator）；本模板用于真实环境验收留痕。

## 元信息

- 任务/验收 ID：{{TASK_ID}}
- **日期**：{{DATE}}（开始/结束；时区）
- **操作者**：<name/role>；**复核人**：<name/role>
- 维护窗口：<开始-结束；窗口编号；流量切走/通知>
- **环境**：
  - 集群名称 / 地址（不记录凭据）：
  - 真实多机拓扑：k8s_master=<n> k8s_node=<n> etcd=<n>；hybrid / control-plane-only；
  - 节点清单（名/IP/role/OS/arch；脱敏）：
  - 云/虚拟化 / 机房：
- **版本**：
  - repo commit：
  - `k8s_version`=<X.Y.Z>（升级：from→to；回滚：from→to）
  - `etcd_version`=
  - Cilium=
  - `k8s_arch`=amd64|arm64；OS family=RedHat|Debian；OS version=
  - 目标版本 / 回滚版本：
- 范围：deploy | add-node | upgrade | rollback | pki-renew | CNI | DNS | T058 | T059 | T060 | T061 | T062 | T063 | T064 | T065 | T066 | ...
- 前置条件：SSH+sudo；inventory；VIP/LB；DNS；镜像可拉取；PDB；备份；证书；磁盘；时间同步；容量；回滚计划
- 状态枚举：**UNVERIFIED | PASS | FAIL | SKIPPED**

## 0. 全局门禁

| # | 区域 | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0-1 | repo | lint + syntax + vars-doc | `make lint` + `python3 scripts/gen_vars_doc.py --check` | rc=0 | UNVERIFIED | | | | |
| 0-2 | repo | T058/T059/T060/T061/T063/T066 静态回归 | `bash tests/...` | rc=0 | UNVERIFIED | | | | |

## 1. 逐项验收

> 每项：命令 + 实际输出摘要 + 期望输出 + 判定 + 证据；`SKIPPED`/`FAIL` 必须写**原因**；`UNVERIFIED` 表示未实测。

### deploy

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| deploy-1 | ssh-ca + deploy | `make ssh-ca ...` + `make deploy INVENTORY=...` | rc=0；幂等 re-run changed=0（例外注明） | UNVERIFIED | | | | |
| deploy-2 | nodes ready | `kubectl get nodes -o wide` | master+node Ready；业务节点约束 | UNVERIFIED | | | | |
| deploy-3 | pods + HA + VIP | `kubectl get pods -A -o wide` + VIP check | 系统 pods Ready；VIP 6443/16443 可达；etcd quorum | UNVERIFIED | | | | |

### add-node

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| add-node-1 | 新节点 | `make add-node NODE=<node>` + `kubectl get node <node>` | Ready；kubeletVersion 一致；containerd | UNVERIFIED | | | | |
| add-node-2 | 组件 + 调度 + 不误伤 | `kubectl get pods -A -o wide` + test pod | kube-proxy/Cilium ready；scheduling；其它节点不变 | UNVERIFIED | | | | |
| add-node-3 | 幂等 | re-run `make add-node NODE=<node>` | changed=0 / 仅例外 | UNVERIFIED | | | | |

### upgrade

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| upgrade-1 | 备份 | `make etcd-backup ...` + `sha256sum -c` + `etcdctl snapshot status` + MANIFEST + PKI/kubeconfig/bin | snapshot + sha256 + 完整备份 | UNVERIFIED | | | | |
| upgrade-2 | serial rolling + serial:1 | playbook `--limit k8s_master`→`k8s_node`；观察 events | serial:1；不中断；不全集群同时重启 | UNVERIFIED | | | | |
| upgrade-3 | drain/cordon/uncordon (T066,D23) | `-e upgrade_drain_cordon_enabled=true -e upgrade_drain_timeout=120s -e upgrade_drain_ignore_daemonsets=true` + `kubectl get node` | 默认关；开启 cordon→drain→uncordon；参数；失败不吞；pods 重新调度 | UNVERIFIED | | | | |
| upgrade-4 | 版本 + Ready | `kubectl version` + `kubectl get nodes -o wide` + pods | apiserver/kubelet == 目标；全 Ready；etcd health | UNVERIFIED | | | | |
| upgrade-5 | CNI + DNS + T058–T065 不回归 | 子项复跑 + smoke | 数据面/DNS；加密/审计/RBAC/PodSecurity/logging/kubelet-CA 保留 | UNVERIFIED | | | | |
| upgrade-6 | 幂等 + drain 关闭对比 | re-run `upgrade_needed=false`；`upgrade_drain_cordon_enabled=false` | changed=0；不 backup/restart；不触发 cordon | UNVERIFIED | | | | |

### rollback

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| rollback-1 | backup verify | `sha256sum -c SHA256SUMS` + snapshot status + MANIFEST | sha256；snapshot；版本/主机匹配 | UNVERIFIED | | | | |
| rollback-2 | `upgrade_action=rollback` + `upgrade_rollback_dir` | ansible-playbook rollback + `kubectl version` + pods + `/healthz` | 版本回旧；healthz ok；etcd restore；`.pre-rollback-*` 保留；服务顺序 | UNVERIFIED | | | | |
| rollback-3 | single/multi etcd 约束 | 单成员；multi `upgrade_rollback_etcd_member_name` + `upgrade_rollback_etcd_initial_peer_url` + `upgrade_rollback_etcd_initial_cluster` + `upgrade_rollback_etcd_data_dir` + 全员恢复 | 未显式拒绝；多成员全员；member/peer/cluster/token 一致 | UNVERIFIED | | | | |
| rollback-4 | 数据边界 + 业务 | snapshot 时刻对比；业务 smoke；CNI/DNS | 快照之后写入会丢失（已告知）；恢复到快照时刻；无回归 | UNVERIFIED | | | | |

### pki-renew

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| pki-renew-1 | `make pki-check` | `make pki-check PKI_DIR=... PKI_WARN_DAYS=30` | rc=0；到期窗口报告 | UNVERIFIED | | | | |
| pki-renew-2 | `make pki-renew` 闭环 | `make pki-renew` + re-run + `make pki-check` | 检查→续签→分发→重启；幂等；维护窗口；备份 | UNVERIFIED | | | | |
| pki-renew-3 | 滚动顺序 + 组件 | 查 restart log；验证 apiserver/etcd/kubelet/kube-proxy/cm/scheduler | etcd→apiserver→cm/scheduler→kubelet/kube-proxy；master/node 分发；not-found 保护 | UNVERIFIED | | | | |
| pki-renew-4 | SAN / force_regen + 无私钥入库 | SAN 变化 `PKI_FORCE_REGEN=yes`；`git status` | SAN 一致；force_regen 显式；无 key/kubeconfig 入库 | UNVERIFIED | | | | |

### CNI 数据面（Cilium）

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| cni-1 | Cilium ready | `kubectl -n kube-system get pods` + `cilium-dbg status`（或 `cilium status`） | cilium + operator ready；无 fatal；模式与变量一致 | UNVERIFIED | | | | |
| cni-2 | pod-to-pod + service cross-node | 双节点 pod ping + service test + connectivity test | 双向；service；跨节点；无丢包 | UNVERIFIED | | | | |
| cni-3 | VIP/ports/scheduling 不变 | 检查 VIP 6443/16443、10.96.0.1:443→6443、kubeProxyReplacement、业务 nodeSelector | C38 不改；业务只在 node；系统 pods 容忍 | UNVERIFIED | | | | |
| cni-4 | after add-node/upgrade | 重跑 | 数据面不回归 | UNVERIFIED | | | | |

### DNS

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| dns-1 | CoreDNS ready | `kubectl -n kube-system get pods -l k8s-app=kube-dns` + logs | ready；无上游错误 | UNVERIFIED | | | | |
| dns-2 | cluster DNS | `nslookup kubernetes.default.svc.cluster.local` + service DNS | 解析 cluster IP + service | UNVERIFIED | | | | |
| dns-3 | external DNS | `nslookup example.com`（或内部域） | upstream 或显式离线例外 | UNVERIFIED | | | | |
| dns-4 | CoreDNS least privilege (T061) | check volumes/SA/ClusterRole；回退开关 | in-cluster SA；no admin.conf；回退默认关 | UNVERIFIED | | | | |
| dns-5 | no regression | after add-node/upgrade/pki-renew re-run | DNS 继续 | UNVERIFIED | | | | |

### T058 secrets at-rest 加密

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t058-1 | flag + config + key perm | unit `--encryption-provider-config` + stat | path；0600 root；aescbc+identity；密钥不入库 | UNVERIFIED | | | | |
| t058-2 | encrypted at rest | create secret + etcd raw get（脱敏） | `k8s:enc:aescbc...`；非明文；旧 identity 可读 | UNVERIFIED | | | | |
| t058-3 | rotation / rollback docs | re-run + docs check | 新增 key→重启→重写 secrets；rotation；rollback；disabled 不丢 key | UNVERIFIED | | | | |

### T059 audit

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t059-1 | flags + policy + log dir | unit flags + stat + policy | `--audit-policy-file` + log-path + maxage/maxsize/maxbackup；policy；目录权限；轮转 | UNVERIFIED | | | | |
| t059-2 | audit event | kubectl op + read log（脱敏摘要） | audit.k8s.io event；secrets/configmaps RequestResponse 策略按 policy；敏感信息不外传 | UNVERIFIED | | | | |

### T060 kube-proxy least privilege

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t060-1 | dedicated kubeconfig | unit kubeconfig + stat + rendered content（勿外传私钥） | `system:kube-proxy` cert；kubeconfig 0600；CA+server；**不用 admin.conf** | UNVERIFIED | | | | |
| t060-2 | RBAC + distribution + restart | clusterrolebinding + node/masters check + restart on change | `system:node-proxier`→`system:kube-proxy`；node scope kubelet 节点分发；证书变更重启；not-found | UNVERIFIED | | | | |

### T061 CoreDNS no admin

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t061-1 | default no admin | check volumes/refs | no admin.conf; in-cluster SA + ClusterRole; kube-dns service | UNVERIFIED | | | | |
| t061-2 | DNS + fallback | DNS checks；fallback render check（默认关） | DNS；fallback only explicit；docs | UNVERIFIED | | | | |

### T062 kubelet CA

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t062-1 | `--kubelet-certificate-authority` | unit flag + CA file + kubelet logs/metrics via apiserver | points to cluster CA; kubelet TLS verified; C39 presigned preserved | UNVERIFIED | | | | |

### T063 pki-renew（见 pki-renew）

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t063-1 | closure + idempotent + docs | `make pki-renew` re-run + check + docs | check→renew→distribute→restart; tags; rolling; backup; window | UNVERIFIED | | | | |

### T064 PodSecurity / Admission

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t064-1 | admission + PodSecurity baseline | unit flags + admission-config + test pods | NodeRestriction; PodSecurity baseline/latest; kube-system exemptions; enforce/audit/warn; version; audit-first | UNVERIFIED | | | | |

### T065 logging + systemd guardrails

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t065-1 | optional log rotation + resource guards | `playbooks/logging.yml` / drop-in render + re-run + journald check | journald/logrotate optional default-off; MemoryMax/CPUQuota/TasksMax conditional; conservative; containerd infinity; disabled preserved | UNVERIFIED | | | | |

### T066 upgrade drain + etcd backup/restore + acceptance

| # | 验收项 | 命令 | 期望输出 | 状态 | 证据 | 原因 | 操作者 | 复核 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| t066-1 | drain/cordon (see upgrade-3) | `upgrade_drain_cordon_enabled=true` + drain params + `kubectl get node` | optional default-off; cordon→drain→uncordon; timeout; ignore-daemonsets; not swallow; serial/upgrade/rollback unchanged | UNVERIFIED | | | | |
| t066-2 | etcd-backup | `make etcd-backup` / `playbooks/etcd-backup.yml` + snapshot status + sha256 + re-run | snapshot save + status; output; no-overwrite; overwrite explicit; 0600/0700; size; idempotent-no-overwrite | UNVERIFIED | | | | |
| t066-3 | etcd-restore single | `RESTORE_CONFIRM=yes ETCD_RESTORE_MODE=single-member ... make etcd-restore` + health + DNS/CNI + kubectl | confirm; maintenance; snapshot; stop; restore; member/snap/db; `.pre-restore-*`; perms; start; single member; data-loss boundary | UNVERIFIED | | | | |
| t066-4 | etcd-restore multi | multi-member full params + `etcdctl endpoint health` + cluster checks | `multi-member`; complete `initial-cluster`; cluster-token; per-member name/peer; shared snapshot; **all stop + all restore + all start**; no partial restore | UNVERIFIED | | | | |
| t066-5 | acceptance docs | checklist + template evidence | all sections; UNVERIFIED→PASS only after real test; no false claims | UNVERIFIED | | | | |

## 签收（Sign-off）

- 结论：UNVERIFIED | PASS | FAIL | SKIPPED（整体；任何 FAIL/SKIPPED/UNVERIFIED 未被明确接受前不得签收 PASS）
- **签收**人：<name>；**日期**：<YYYY-MM-DD>；角色：<operator/QA/reviewer>
- 复核人：<name>；日期：
- 已知风险 / 例外（SKIPPED/FAIL 原因 + 接受人）：
- 遗留问题 / 待办：
- 证据位置（脱敏；不含密钥）：
- 回滚 / 清理：`.pre-restore-*` / `.restore-*` / `.pre-rollback-*` / backups 处置（**不自动删除**；确认无误后人工清理）
