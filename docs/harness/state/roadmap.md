# 任务清单（Roadmap）· k8s 二进制 Ansible 部署

> 状态：**已复核定稿（v1.37，Planner，2026-12-08）**，在 v1.36 基线之上追加生产硬化。上游：`spec.md`（G1–G34 / A1–A53 / C1–C39 / D1–D23）。
> v1.37 来源：代码级对照官网二进制/HA 安装审计（结论：受控内网有条件生产）。补齐 P0（secrets at-rest 加密、审计）/P1（kube-proxy/CoreDNS 去 admin 凭据、kubelet CA 显式校验、证书续签闭环、PodSecurity）/P2（日志轮转+资源护栏、drain/cordon+etcd 备份恢复入口+真实验收清单）。
> 新增 **T058-T066**；任务数 **64**（done 59 / todo 5 / T037 superseded）。state `EVALUATING` / `T062` / `next_action: eval T062 (r1)`。
 > v1.25 变更：补充需求——明确 **K8s 集群证书有效期与续签支持**。现状：CA/leaf 默认 3650 天，续期窗口 30 天（`pki_renew_before_seconds`），converge 可重签、`pki_force_regen=true` 强制重签；缺显式检查/续签入口与运维流程。
> 新增 **T033 K8s 证书有效期与续签收口**；C23/A26/D13；任务数 **33**；state `BUILDING` / `T033` / `next_action: "build T033"`。
 > v1.24 变更：补充需求——定义 **SSH 用户证书签发/续签受控流程**（T031 节点侧信任已完成；补齐用户证书 `-V` 有效期、签发/续签入口、轮换约定）。
> 新增 **T032 SSH 用户证书签发/续签流程**；C22/A25/D12；任务数 **32**；state `BUILDING` / `T032` / `next_action: "build T032"`。
 > v1.23 变更：补充需求——新增 **SSH CA 免密登录 + 免密提权用户** 独立 role。通过 SSH User CA 信任节点登录，并配置受控 sudo 免密提权用户；CA 私钥不入库。
> 新增 **T031 SSH CA 免密访问 role**；C21/A24/D11；任务数 **31**；state `BUILDING` / `T031` / `next_action: "build T031"`。
> v1.22 变更：补充需求——证书生成依赖 `openssl`，制品解压依赖 `tar`/`unzip`（RHEL 可为 `tar.x86_64`/`unzip.x86_64`）。
> 新增 **T030 基础工具依赖前置**（base/prereq 统一安装+校验，包名按 OS 映射可变量覆盖，fail fast 可诊断，幂等）；
> C20/A23/D10；任务数 **30**；state `BUILDING` / `T030` / `next_action: "build T030"`。
> v1.21 变更（用户决策 C）：**改为混合拓扑**——默认 `k8s_topology: hybrid`，master 兼作 Node，
> `control-plane` play **显式装配** `containerd`/`kubelet`/`kube-proxy` 并打 `control-plane:NoSchedule` 污点；
> `control-plane-only` 保留为可选模式（v1.19 行为不回退）。新增 **T027**（拓扑开关+运行时装配）、
> **T028**（污点与调度隔离）、**T029**（双拓扑回归+端到端验收）；C4/C17/A13/A19/D6 改写，新增 A22/D9；
> 任务数 **29**；state `BUILDING` / `T027` / `next_action: "build T027"`。
> v1.20 变更：用户清理全部 k8s 组件后手动重装，`make deploy` 永久卡在 `etcd:service`
> **项目 DONE（2026-11-30）**：T026 r1 = PASS（`reports/T026-r1.md`）——清理后冷启动
> `make deploy` rc=0（618s<900s 有界）、etcd 启动有界+fail fast、幂等 rc=0；**26/26 accepted**。
> （unit `Type=notify` + `TimeoutStartSec=0` 无限等待，冷启动无 quorum → 永不 READY）。新增 **T026 服务启动有界性**
> （etcd 启动有界 + fail fast 可诊断），C19/A21/D8；任务数 **26**；state `BUILDING` / `T026` / `next_action: "build T026"`。
> v1.19 变更：用户真机复跑发现三 master 仍 `containerd active`（`control-plane.yml` roles 含 `containerd`），违反决策 B；
> **项目 DONE（2026-11-30）**：T025 r1 = PASS（`reports/T025-r1.md`）——master containerd inactive/disabled、
> node 侧零影响、真机 `make deploy` rc=0 且四主机 changed=0 failed=0；**25/25 accepted**。
> v1.18 的 C17/A19/D6 只点名 kubelet/kube-proxy，漏列 CRI 运行时。新增 **T025 控制面移除 containerd**
> （control-plane play 不编排 containerd + master 历史残留幂等 stop/disable + 真机 deploy rc=0 且 node 不受影响）；
> 任务数 **25**；state `phase: BUILDING` / `active_task: T025` / `next_action: "build T025"`。
> v1.18 变更（用户决策 B）：**master 彻底非 Node**——master 只装控制面必要组件，node 只装 node 必要组件。
> 改写 T023 验收（标准拓扑不产生/不等待 master Node，taints 仅混合拓扑入口）；新增 **T024 真机 PKI 集群一致性**
> （三 master CA 同指纹 + node 凭据分发 + `make deploy` rc=0）；C18/A20/D7；任务数 **24**；
> state `phase: BUILDING` / `active_task: T023` / `next_action: "build T023 (r3)"`。
> **项目 DONE（2026-11-30）**：T024 r1 = PASS（`reports/T024-r1.md`）——三 master CA 对齐、etcd 健康、
> node Ready、真机 `make deploy` rc=0 且四主机 changed=0 failed=0；**24/24 accepted**。
> 状态更新（2026-11-30）：**T023 r3 = PASS → done**（报告 `reports/T023-r3.md`；28/0/0 ×2、牙齿真实注入判红、两次独立真机 deploy 无 kubelet 证书/等待 Node 失败）；
> 当前推进 **T024 真机 PKI 集群一致性**；done_tasks 23 / planned 24。
> v1.17 变更：用户要求优化实测 bug（`make deploy` 在 master 缺 kubelet 证书 → rc=2）→ 新增 **T023 控制面组件归属收口**：
> `control-plane` play 不含 `kubelet`，kubelet/kube-proxy 只在 `node` play；C17/A19/D6；QAgate normal；依赖 T022；任务数 **23**；
> state `phase: BUILDING` / `active_task: T023` / `next_action: "build T023"`。
> 状态更新（2026-11-27）：**T020 r2 = PASS → done**（报告 `reports/T020-r2.md`）；**22/22 任务全部 accepted，项目 DONE**。
> 状态更新（2026-11-27）：**T021 r1 = PASS → done**（报告 `reports/T021-r1.md`；A18 达标）；**T022 r1 = PASS → done**；当前推进 **T020 r2 评估**。
> v1.16 变更：新增 **T022 真实部署环境项收口**（用户 real run：`make deploy INVENTORY=inventory/hosts.ini keepalived/haproxy/kubelet 实跑）。决策 **C16**；验收落点 **T022**；QAgate normal；T001–T021 保持进度，计划任务数 **22**；state `phase: BUILDING` / `active_task: T022` / `next_action: "build T022"。
> v1.15 变更：新增 **T021 开源协议 MIT**（用户补充）。决策 **D5**；验收 **A18**；测试方式：静态（LICENSE/MIT 文本 + README 许可声明）；QAgate normal；T001–T020 保持进度，计划任务数 **20**（T020 在承载、待 r2 eval）。
> v1.13 变更：**T016 → done（r1 = PASS），全部 19 个任务 accepted，项目 DONE**。独立复跑 `full_flow.sh` **310/0/2 ×2**（归一化 diff **0 行**）；门禁 `lint` rc=0 / `test-e2e` 62/0 / `test-taints` 175/0 / `test-add-node` 277/0/2 / `test-upgrade` 307/0/2；牙齿 4 族全红；文档 886 变量零漂移；全量 `make test` 未跑（契约 §9.3）。
> 唯一环境性发现：`full_flow.sh` **不保证并发安全**（两实例共用固定端口 + 按进程名清理会互杀）→ 假红已定性；`make deploy` 实跑 keepalived/haproxy/kubelet 问题 → 收口于 **T022**。
> ①node1 沙箱补真实 `kube-proxy`（升级组件清单含它；装配需显式 `kube_proxy_cluster_cidr`）；②空 `ports` 放行；
> ③Cilium 断言按 `cilium_manifest_path`。另修 2 个测试自身缺陷（add-node `in argv`、upgrade `$1` 外层展开），
> 产品代码零改动。下一步 **T016 r1 独立评估**（双跑 12–13 分钟/次 + 牙齿），通过后项目 DONE。
> 注（v1.11，2026-11-23）：**T016 进行中**（`1ea6f55` 已交付全流程脚本/文档/真实编排；`--static-only` **100/0**）。
> 全流程首跑 **282/12/2**（rc=2）的 12 条失败已定位：①node1 沙箱从未装 `kube-proxy` → worker 升级备份首项成功后
> 在第二项中止（连带 node 升级/回滚 9 条）；②`snapshot_problems` 把 `ports=` 空串判无效（3 条）；③Cilium 断言找
> `$SB/etc/cilium/` 而真实路径是 `$SB/etc/kubernetes/cilium/cilium.yaml`（1 条）。修完需双跑一致 + 证据入契约 §8/§9。
> 注（v1.10，2026-11-21）：T019 r1 = **PASS**（功能 5 / 幂等 5 / 可配置 4 / 测试 4 / 结构 5 / 安全 5，完整度 4），
> 独立复跑 `test-upgrade` **305/0/2** ×2（归一化 diff 0 行），牙齿 5 变异家族全红，宿主零污染。
> 遗留 D1 MINOR（`task_status` 依赖 default stdout callback）、D2（D5 负例仅在 fake 根）、D3（全量未跑）→ 由 **T016** 顺手修。
> 评估由主会话代做（`harness-evaluator` 免费额度受限），报告 `reports/T019-r1.md` 已注明。
> 注（v1.9，2026-11-20）：T018 r1 = **PASS**（功能 5 / 幂等 5 / 可配置 4 / 测试 4 / 结构 5 / 安全 5，完整度 4），
> 独立复跑 `test-add-node` **276/0/2** ×2（归一化 diff 4 行），牙齿 4 变异家族全红，宿主零污染。
> 遗留 D1 MINOR（D6 静态断言仅校验文本）、D2（自愈后需重启 kubelet，文档化）、D3（全量未跑）→ 由 **T016** 顺手修。
> 评估由主会话代做（`harness-evaluator` 免费额度受限），报告 `reports/T018-r1.md` 已注明。
> 注（v1.8，2026-11-19）：T017 r1 = **PASS**（功能 5 / 幂等 5 / 可配置 4 / 测试 4 / 结构 4 / 安全 5，完整度 4），
> 独立复跑 `test-e2e` **59/0 ×2**（328s/327s，内层 sandbox 30/0/3），自建 stub 五态 + 4 组缺值负例全部按预期，
> 牙齿 5/5 全红。D1–D5 全为 MINOR，并入 **T016** 顺手修（不新立任务）。全量 16 套件 = **2501** 未实跑。
> 注（v1.7，2026-11-19）：T015 r1 = **PASS**（功能 5 / 幂等 5 / 可配置 4 / 测试 4 / 结构 5 / 安全 5，完整度 4），
> 独立复跑 `test-upgrade` 268/0/2 ×2（612s/607s，归一化 diff 0 行），全量核对 15 套件 = **2473/0**（未独立重跑）。
> 遗留 **D1 MAJOR**（E7/E8 的 `upgrade_bin_dir` 指向空 `fake-bin`，backup 阶段先失败，制品 sha/版本断言从未执行）
> 与 D2–D8 MINOR → 由 **T019** 在 T016 前关闭。
> 注（v1.6，2026-11-17）：T014 r1 = **PASS**（功能 5 / 幂等 5 / 可配置 4 / 测试 4 / 结构 5 / 安全 5，完整度 4），
> 独立复跑 `test-add-node` 231/0/2 ×2（649s/648s，逐条 diff 0 行），全量核对 14 套件 = **2205/0**（未独立重跑）。
> 遗留 **D1/D2 MAJOR**（零影响快照空值不显式失败；证书幂等仅「文件存在」短路）→ 由 **T018** 在 T016 前关闭；
> D3–D8 MINOR 并入 T018。
> 注（v1.5，2026-11-13）：T013 r1 = CHANGES_REQUESTED（D1 `--check` rc=2 BLOCKER；D2 真机入口空跑 MAJOR），
> 修复提交 `2e3ea76` 后 **r2 = PASS**（功能 5 / 幂等 5 / 可配置 4 / 测试 4 / 结构 5 / 安全 5，完整度 4）。
> 遗留 MINOR：R2-D1 A4 仅查工作区（不检测已提交改动）、R2-D2 `hosts.example` 指向 `hosts.ini`（照抄会 0 主机空跑 rc=0）、
> R2-D3 kubectl 绝对路径无安装说明、R2-D4 role 缺失时哈希断言恒真 → 在 T016 文档/验收中顺手修。
> 注（v1.4，2026-11-12）：T012 r1 = PASS（accepted，被测 `37896d8`，六项 4/5/4/4/4/5，完整度 3）。
> 遗留 **D1–D3 已提升为阻塞 T016 的修复项**（不是 T012 返工）：D1 real 模式 API 不可达时空集恒真 PASS、
> D2 `--image` Job 创建失败降级 SKIP、D3 参数缺值死循环（实测 `rc=124`）→ 全部由 **T017** 关闭；
> D4–D9（清理静默、static+real 强制 kubeconfig、Service IP/CoreDNS 版本双源、kubepods 清理粒度、
> 静态仅查存在、meta 仅 `SKIP>=3`）中 **D4/D6/D9 纳入 T017**，其余在对应任务顺手修。
> 注（v1.3，2026-11-09）：T010 起凡涉及「Pod / 镜像 / `cilium status` / 节点 Ready」的验收，
> 一律按 **spec R1 v1.4 无镜像范式**执行：**目标验收保留在摘要中**，同时给出本环境可判定的
> 下沉验证面，并在契约 §5 逐项声明「未验证」+ 真机复验步骤；**不得**把下沉验证表述为已达成目标验收。
> 注（v1.4，2026-11-10）：T010 r1 评估 PASS，遗留非阻塞项——**D4（真机前必做）**：渲染清单需补
> operator `coordination.k8s.io/leases` RBAC 与 CNI 安装 initContainer（否则 §5.7 真机步骤可能失败）；
> **D2/D3/D5（测试卫生）**：B5 宿主快照仍有全局 vxlan 计数与采集失败静默、`pkill -f` 匹配过宽、
> cluster-id/API endpoint/version 缺动态变体 → 在 T011/T012 的测试中避免同类问题，或另立收尾任务。

## 增量任务（v1.20）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T023 | done | 控制面组件归属收口（master 彻底非 Node） | `playbooks/control-plane.yml`, `playbooks/site.yml`, `tests/t023/`, `docs/usage.md` | `control-plane` play 不含 `kubelet`/`kube-proxy` 且不等待 master Node（taints 不在该 play 编排或对标准拓扑 no-op）；master 上 kubelet 非 active；`kubectl get nodes` 不含 master；真机 deploy 日志不再出现 kubelet 证书/等待 Node 失败（剩余失败只能归因 T024 PKI/API）[C17/A13/A19] | T022, T016 | 静态断言（含牙齿）+ 真机 deploy 日志 | normal |
| T024 | done | 真机 PKI 集群一致性（共享 CA + node 凭据分发） | `roles/pki/`, `roles/kubelet/`, `playbooks/`, `tests/t024/` | 三 master 的 `kubernetes-ca`/`etcd-ca`/`front-proxy-ca` sha256 指纹逐一对齐；etcd 3 成员 `endpoint health` 全 healthy；node kubelet 凭据由控制面分发、kubelet active、Node Ready；`make deploy INVENTORY=inventory/hosts.ini` rc=0 且二次执行不回退 [C18/A20] | T023 | 真机 deploy rc=0 + 指纹/etcd/Node 断言 | normal |
| T025 | done | 控制面移除 containerd（node-only 运行时收口） | `playbooks/control-plane.yml`, `tests/t025/`, `docs/usage.md` | `control-plane` play 的 roles 不含 `containerd`；master 上 containerd 非 active（历史残留幂等 stop/disable）；`node` play 仍含 `containerd` 且 node 上 active、`crictl info`/Node Ready 不回退；真机 `make deploy INVENTORY=inventory/hosts.ini` rc=0 且四主机 changed=0 [C17/A19/D6] | T024 | 静态断言（含牙齿）+ 真机 deploy + 服务状态读回 | normal |
| T026 | done | etcd 服务启动有界性（冷启动不挂起） | `roles/etcd/`, `tests/t026/` | `etcd.service` `TimeoutStartSec` 有限（非 0/infinity）；空数据目录冷启动下 `make deploy` 的 etcd:service 步骤有界（rc=0 或明确 fail，不得无限挂起），超时输出可诊断信息；已有集群幂等重跑不回退 [C19/A21/D8] | T025 | 静态断言 + 冷启动真机复跑（有界计时） | normal |

## 增量任务（v1.21）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T027 | done | 混合拓扑开关 + 控制面显式装配运行时（kubelet/containerd/kube-proxy） | `playbooks/control-plane.yml`, `playbooks/site.yml`, `roles/kubelet/`, `roles/containerd/`, `roles/kube-proxy/`, `roles/pki/`, `tests/t027/`, `docs/usage.md` | `k8s_topology` 支持 `hybrid`（默认）/`control-plane-only` 且非法值 fail fast；`hybrid` 时 `control-plane` play 显式含 `containerd`/`kubelet`/`kube-proxy`，kubelet 凭据由 PKI 权威机签发/分发，真机三 master 注册为 Node 且 `Ready`、三者 active、`crictl info` 正常；`control-plane-only` 时 master 仍非 Node、三者非 active；真机 `make deploy` rc=0 且二次执行 `changed=0` [C17/A19/A22] | T026 | 静态断言（含牙齿：删角色/改开关）+ 真机 deploy + Node/服务读回 | normal |
| T028 | done | 控制面污点与调度隔离（业务只落 node） | `roles/taints/`, `playbooks/control-plane.yml`（或 `site.yml`）, `tests/t028/` | `hybrid` 下三 master 带 `node-role.kubernetes.io/control-plane:NoSchedule` 污点与角色标签（API 读回、二次执行 `changed=0`）；不带 toleration 的工作负载 **0 副本落 master**、带 toleration 可落 master；`[k8s_node]` 业务调度不回退；`control-plane-only` 不产生污点任务 [C4/C17/A13/D9] | T027 | 静态断言 + 真实 kube-scheduler 绑定判定 + API 读回 | normal |
| T029 | done | 双拓扑回归 + 文档收口 + 端到端验收 | `tests/t023/`, `tests/t025/`, `tests/e2e/full_flow.sh`, `README.md`, `docs/usage.md`, `docs/variables.md`, `tests/t029/` | t023/t025 按 `k8s_topology` 双模式断言（hybrid 正向 + control-plane-only 不回退）；README/usage 写明默认混合拓扑与 `get nodes` 可见 master、业务隔离靠污点；真机 `make deploy` rc=0、二次 `changed=0`、三 master Ready+污点、node Ready、etcd healthy、`/healthz` ok；全门禁 rc=0 [A13/A19/A22] | T028 | 真机端到端（两模式）+ 全量门禁 | normal |

## 增量任务（v1.22）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T030 | done | 基础工具依赖前置（openssl/tar/unzip） | `roles/base/`（或 prereq）, `roles/pki/`, `roles/download/`, `tests/t030/`, `docs/variables.md` | 目标主机确保 `openssl`、`tar`、`unzip` 可用（包名按 `ansible_os_family` 映射且可变量覆盖，如 RHEL `tar`/`unzip`）；base/prereq 安装幂等（二次 `changed=0`）；缺失/安装失败时 fail fast 输出工具名+期望包名+修复提示；pki 的 openssl 探测与 download/unarchive 不因缺工具中途晦涩失败 [C20/A23/D10] | T029 | 静态断言 + 牙齿（移除工具/改包名变量）+ 受限环境真实执行/真机复验 | normal |

## 增量任务（v1.23）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T031 | done | SSH CA 免密登录 + 免密提权用户 role | `roles/ssh-ca/`（或等价命名）, `playbooks/` 接线, `tests/t031/`, `docs/usage.md`, `docs/variables.md` | 节点 sshd 信任配置的 SSH User CA 公钥（受管 `TrustedUserCAKeys` 文件，权限正确）；sshd 配置幂等并校验；运维用户存在且 sudoers NOPASSWD 规则幂等（范围可变量收窄，默认受控）；二次执行 `changed=0`；缺 CA 公钥/关键输入 fail fast 可诊断；仓库无私钥 [C21/A24/D11] | T030 | 静态断言 + 牙齿（删 CA key/改 sudoers/破坏 sshd 配置）+ 受限环境真实执行/真机复验 | normal |

## 增量任务（v1.24）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T032 | done | SSH 用户证书签发/续签受控流程 | `scripts/` 或等价入口, `docs/usage.md`, `tests/t032/`, `Makefile`（可选） | 提供受控签发/续签入口：接受 CA 私钥外部路径、用户公钥、principals、identity、有效期（默认 `+8h` 可覆盖）；缺输入/CA 私钥不存在/ssh-keygen 不可用 fail fast；生成的用户证书含预期 principals/identity/有效期且权限 0600；文档含续签（重签替换）与轮换约定；不将 CA 私钥写入仓库 [C22/A25/D12] | T031 | 静态断言 + 牙齿（删 -V/删 fail-fast/放宽权限）+ 临时 CA 沙箱真实签发验签 | normal |

## 增量任务（v1.25）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T033 | done | K8s 证书有效期与续签收口 | `docs/usage.md`, `docs/variables.md`（如需）, `scripts/` 或 playbook/Makefile 入口, `tests/t033/` | 文档明确 CA/leaf/SA 有效期（3650/3650/无）、续期窗口（`pki_renew_before_seconds` 默认 30d）、`pki_force_regen` 边界、SAN 变化需强制重签；提供可执行证书到期检查入口；提供续签操作流程（converge/force_regen）及组件 reload/restart 约定；不泄露私钥 [C23/A26/D13] | T032 | 静态断言 + 牙齿（删有效期/续签说明或检查入口）+ 沙箱/命令级验签 | normal |

## 增量任务（v1.26）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T035 | done | add-node VIP 路由救急（新节点可达 k8s_vip，与 node.yml 对齐） | `playbooks/add-node.yml`, `roles/add-node/`, `docs/usage.md`, `tests/add-node/` | 新节点无 k8s_vip 路由时，add-node 在 kubelet 前 `ip route replace k8s_vip/32 dev k8s_vip_interface`（仅当 `k8s_vip` 非空且当前 `ip route get` 经网关）；`k8s_vip_interface` 可配置默认 `ens192`；只改本节点路由、不影响既有节点；kubelet 能连 `k8s_vip`；二次 `changed=0`；`--check` 零写入；**不改 kubelet_apiserver_url/k8s_apiserver_port/haproxy_port 口径** [A14/C4] | T034 | 静态断言 + 沙箱新节点 + `ip route get` 复核 + 牙齿（删 route → 红） | normal |
| T034 | done | 加节点凭据自举（新节点无 CA 一条命令可加入） | `playbooks/add-node.yml`, `roles/add-node/`, `roles/pki/`（如需）, `docs/usage.md`, `docs/variables.md`（如需）, `tests/add-node/` | 新节点无 CA/kubelet 凭据时，`add-node.yml -l <new>` 单命令从 PKI 权威机取得既有 CA、签发并分发 kubelet cert/key；节点无 `ca.key`；节点注册且 Ready 条件存在；权威机/既有节点 CA 与产物哈希不变；二次 `changed=0`；权威机缺 CA fail fast 且不落新证书；`--check` 零写入；`preissued` 不回退 [C24/A27/D14] | T033 | 静态断言 + 沙箱新节点首跑/幂等/牙齿（删自举、复制 ca.key、删权威机 CA）+ 真机最小复验 | normal |
| T037 | superseded | 修复 kube-system 无 Cilium + CoreDNS CrashLoopBackOff（CNI=Cilium + k8s-node-02 NotReady 根因；**由 T046 r2 接续，勿重复评估**） | `roles/cilium/`, `roles/cluster-addons/`, `roles/kube-proxy/`, `roles/add-node/`, `docs/usage.md`, `tests/`, `docs/harness/state/` | `kubectl get daemonset -A` 出现 `kube-system/cilium`；`cilium` pods Running；Cilium CRD/RBAC/SA；**apply `cilium_manifest_path`**（roles/cilium 只 render 不自动 apply）；`cilium_kube_proxy_replacement=false` + `cilium_kube_proxy_enabled=true`；`kube-proxy` systemd on `k8s-node-02` active；`/etc/cni/net.d` 非空；CoreDNS `kubectl -n kube-system get pods -l k8s-app=kube-dns` 全 Ready、无 `CrashLoopBackOff`、readiness `/ready:9153` 非 404、`kube-dns` endpoints 非空、`kubectl -n kube-system logs <coredns> --previous` 无 `SIGTERM`+`ready`/`CrashLoop`；`kubectl get node k8s-node-02` `Ready=True` 或如实说明剩余；`kubectl -n kube-system get events` 无持续 `BackOff/Unhealthy`；**不改 T034/T035/T036；不硬改 Corefile 掩盖；不 `make deploy` 全量；不自判 PASS** [C6/A10/A11/A14/C18] | T035 | 静态断言 + 沙箱 + 真机最小复验；先复现 `kubectl get ds -A` no `cilium` + `kubectl -n kube-system get pods` coredns `CrashLoopBackOff` readiness 404 + `kube-dns` empty + no `kube-system` DS + `kubectl -n kube-system get configmap coredns` + `kubectl -n kube-system get events`；牙齿（删 apply cilium / 不修 coredns → 红） | normal |
| T036 | done | 外部主机通过 k8s_vip 使用 kubectl（长期外部主机 + VIP，docs-only） | `docs/usage.md`, `docs/harness/state/contracts/T036.md` | `docs/usage.md` 在 `## 加节点` 与 `## 升级` 之间新增 `## 外部主机通过 k8s_vip 使用 kubectl（长期外部主机 + VIP）`：症状 `couldn't get current server API group list...dial tcp k8s_vip:k8s_apiserver_port...i/o timeout`；**kubectl 连不上 server（k8s_vip 不可达）非证书/RBAC**；server 口径 `k8s_vip=10.0.0.100`/`k8s_vip_interface=ens192`/`k8s_apiserver_port=6443`/`haproxy_port=16443`；`admin.conf server=https://k8s_vip:k8s_apiserver_port`；`kubelet_apiserver_url=https://k8s_vip:k8s_apiserver_port`；`k8s_vip:haproxy_port -> k8s-master-0X:k8s_apiserver_port`；`k8s_vip` /32 on master `k8s_vip_interface`、外部主机不自动可达；长期外部主机+VIP 检查清单（路由/同二层/网关/VRF/firewall/暴露 VIP+端口/TLS SAN/kubeconfig 不泄露私钥）；k8s 节点 vs 外部主机（T035 `ip route replace k8s_vip/32 dev k8s_vip_interface` 不修外部主机）；可复制命令（在 k8s master 执行取 admin.conf + scp `~/.kube/config` + `kubectl get node`）；降级 `kubectl config set-cluster <cluster> --server=https://k8s-master-01:6443` 或 `:16443` haproxy（失去 VIP HA）；kubectl 默认校验 TLS；`certificate-authority-data` 来自 admin.conf；不 `--insecure-skip-tls-verify`；`cluster=kubernetes`/`user=kubernetes-admin`/`kubernetes-admin@kubernetes` 不假设 cluster 名先 `kubectl config get-clusters`；**不泄露 `client-key-data`/`ca.key`/`kubelet.key`**；**不改 `kubelet_apiserver_url`/`k8s_apiserver_port`/`haproxy_port`；不改 `admin.conf` 生成；不新增自动 `ip route replace` 给外部主机；不写代码；不改 add-node/kubelet/PKI；不覆盖 T035；不改 active_task=T035；不自判 PASS** | T035 | `make lint` + `python3 scripts/gen_vars_doc.py --check` + `git diff --check` + 内容断言（不跑全量 deploy；不破坏 T034/T035） | normal |

## 增量任务（v1.29）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T039 | done | ssh-ca 自生成 SSH User CA 密钥对（项目根路径；私钥不入库） | `roles/ssh-ca/`, `.gitignore`, `inventory/group_vars/all/main.yml`, `docs/usage.md`, `docs/variables.md`, `tests/t031/`, `docs/harness/state/contracts/T039.md` | `roles/ssh-ca` 可生成 `ssh-keygen -t ed25519 -N '' -C k8s-user-ca` 密钥对；路径默认项目根路径可变量覆盖；私钥 0600、公钥 0644；**私钥 `.gitignore` 且不提交/不分发到节点**；公钥自动作为本次 `ssh_ca_pubkey_file` 输入；已存在密钥不覆盖（幂等、`changed=0`）；缺 `ssh-keygen` fail fast；不把 ssh-ca 放回 `site.yml`；不改 T034/T035/T036/T037 已定语义；`not self-PASS` [C21/C22/A24/A25/D11/D12] | T038 | 静态断言 + 沙箱生成/幂等/牙齿（删生成/覆盖私钥/入库→红）+ `make lint`/`syntax`/`gen_vars_doc`/`skeleton`/`full_flow --static-only`/`tests/t031` | normal |
| T038 | done | ssh-ca 不放入 `site.yml`；作为部署前免密登录前置 | `playbooks/site.yml`, `playbooks/ssh-ca.yml`, `roles/ssh-ca/`, `Makefile`, `README.md`, `docs/usage.md`, `docs/variables.md`, `tests/t031/`, `tests/skeleton/`, `tests/e2e/full_flow.sh`, `docs/harness/state/` | `site.yml`(/`make deploy`) **不再 `import_playbook: ssh-ca.yml`**，只 `control-plane→node→taints`；`playbooks/ssh-ca.yml` 保留；**免密登录前置顺序：已有 `ansible_user`+`ansible become` → `ansible-playbook playbooks/ssh-ca.yml` → `playbooks/site.yml`/`make deploy`**；`make deploy` 不再要求 `ssh_ca_pubkey` 等 ssh-ca 变量；`ssh-ca` **不写任何 k8s 集群组件、不破坏 T037**；不改 `roles/ssh-ca` 安全语义（`TrustedUserCAKeys`,`ssh_ca_principals`,`ssh_ca_user`,`NOPASSWD`,`no private key`,`fail fast`,`k8s-node-01` `k8s-node-01` `k8s-node-01`, `not `k8s-node-01` verified`); 二次 `changed=0`; docs/usage/README `site` not ssh-ca; tests static + t031; no `kubectl replace`, no `make deploy` full proof, no `kubectl reset`. [C21/C15/A17/D11/T031] | T031 | `make lint`, `syntax`, `gen_vars_doc`, `skeleton`, `full_flow --static-only`, `tests/t031`, `test_add_node_flow`, T034/T035/T036; not self-PASS | normal |

| T040 | done | 文档补充：ssh-ca 免密登录/提权实操流程 + 证书续签命令 | `docs/usage.md`, `README.md`（如需）, `docs/harness/state/contracts/T040.md` | docs-only：写清「root 引导（密码外部传入）→ `ssh_ca_keygen=true`（默认 `<repo>/ssh_user_ca`）→ `playbooks/ssh-ca.yml` → 二次 `changed=0`」；写清验证证据（`ssh -v` 出现 `ED25519-CERT` / `Server accepts key`、节点无 `authorized_keys`、`sudo -n id` → uid=0、`ansible ping` N/N、`sshd -T | grep trustedusercakeys`）；写入续签命令 `bash scripts/ssh_user_cert.sh --ca-key ./ssh_user_ca --pubkey ~/.ssh/id_ed25519.pub --principals zhangsan --identity zhangsan@k8s-cluster --validity +30d` 及到期症状（`Permission denied (publickey)`）与检查方式（`ssh-keygen -L -f ~/.ssh/id_ed25519-cert.pub`）；密码/私钥不入库（vault 或仓库外 `-e @file`）；不改 role 语义、不新增变量、不跑 `make deploy` [C21/A24/T039] | T039 | 静态断言（文档含关键命令与证据串）+ `make lint`/`syntax`/`gen_vars_doc --check`/`skeleton`/`full_flow --static-only` | normal |
| T041 | done | PKI 首次部署：服务不存在时跳过 kube-apiserver/kubelet reload | `roles/pki/tasks/cluster_target.yml`, `tests/pki/`, `docs/harness/state/contracts/T041.md` | 首次全新部署（apiserver/kubelet unit 尚未安装）时 PKI 分发不因 reload 找不到服务而失败；证书变更且服务已存在时仍 reload；不吞真实 restart 失败；不改端口/VIP/T037 语义 | T024 | `make lint`/`syntax`/`gen_vars_doc`/`skeleton`/`full_flow --static-only` + pki 测试 + t034 | normal |
| T042 | done | PKI clean-node 备份：源目录不存在时跳过备份断言 | `roles/pki/tasks/cluster_backup.yml`, `tests/pki/`, `docs/harness/state/contracts/T042.md` | `/etc/kubernetes/pki` 或 etcd 数据目录不存在的干净节点上，备份步骤不误失败；源存在时仍备份并断言非空；不吞真实备份错误 | T024 | `make lint`/`syntax`/`gen_vars_doc`/`skeleton`/`full_flow --static-only` + pki 测试 | normal |

## 增量任务（v1.30 生产可用 / 一条命令部署收口）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T043 | done | 受管 kubectl 安装 + 路径统一 | `roles/kube-apiserver/` 或新 `roles/kubectl/`, `playbooks/control-plane.yml`, `playbooks/taints.yml`, `group_vars`/defaults, `tests/` | master 安装与 `k8s_version` 一致的 kubectl 到固定路径（幂等、sha256）；control-plane post_tasks/cluster-addons/taints 使用同一变量路径；干净节点无手工拷贝也能 apply RBAC/CoreDNS/taints；不改 VIP/端口口径 [G14/G15] | T007,T023 | TDD 静态+沙箱（缺 kubectl→红）+ `make lint/syntax` | normal |
| T044 | done | master+node VIP 路由覆盖（含 control-plane） | `roles/*`/`playbooks/control-plane.yml`/`playbooks/node.yml`, `tests/` | 所有 master 与 node 在 kubelet/控制面访问前可达 `k8s_vip/32`（路由幂等）；修复 master-03 注册失败/Pod→VIP no-route 的主机侧前提；不改 `kubelet_apiserver_url`/端口 [G18/A14] | T035,T007 | TDD + t035 回归 + 静态断言 control-plane 路径 | normal |
| T045 | done | containerd 代理 + SELinux policy 可配置 | `roles/containerd/`, `roles/base/`, `inventory/group_vars/all/main.yml`, `docs/usage.md`, `tests/` | containerd systemd drop-in 支持 HTTP_PROXY/HTTPS_PROXY/NO_PROXY（默认可配，NO_PROXY 含 localhost/127.0.0.1/节点/10.96.0.0/12/10.244.0.0/16/VIP）；base role 支持 `base_selinux_state+policy`（或等价可用模式）使 haproxy 可绑 16443；幂等 [G19/G20] | T008,T030 | TDD + 现有 base/containerd 测试 | normal |
| T046 | done | Cilium 真正接管 CNI（r2：真实 flag 键名 / 二进制 initContainer / 配置生效性 / 去 bridge） | `roles/cilium/`, `playbooks/node.yml`, `playbooks/control-plane.yml`, `playbooks/verify.yml`, `tests/t037/`, `tests/t046/` | ConfigMap 键必须是 agent 真实 flag（连字符；无点号键）；DaemonSet 含 `install-cni-binaries` initContainer 把 `/opt/cni/bin/cilium-cni` 拷入宿主；`cilium_apply` 在 deploy 生效且 apply 后 `rollout restart`+`rollout status`；Cilium 写 `05-cilium.conflist`，无 active `10-bridge.conflist`（node 与 control-plane 都不得写 bridge）；`cilium status` Cilium OK；`verify.yml` 逐节点断言 cilium-cni 落盘/conflist 存在/无 bridge/DS Ready；测试含反向断言（点号键、bridge copy、缺 initContainer、不重启均判红）[G16/G21/C26/C27] | T037,T043,T044,T045 | TDD 静态+反向断言 + t037/t046 回归（真机功能面见 T048） | normal |
| T047 | done | taints/kubelet clusterDNS 幂健壮性 | `playbooks/taints.yml`, `playbooks/node.yml`, `tests/` | taints 不因非执行 master 缺 kubectl 失败（run_once/委托到有 kubectl 的 master）；clusterDNS→kube-dns 步骤不被错误 skipped；幂等 [G14/G21] | T043,T028 | TDD 静态+回归 | normal |
| T048 | blocked | 干净节点一条命令部署真机验收（功能面） | `docs/`, `tests/e2e/`（真机验收脚本/记录）, `state/reports/` | 按 T051 流程清理后 `make deploy INVENTORY=inventory/hosts.ini` **RC=0**；4/4 Ready；cilium DS N/N、CNI 仅 Cilium；**host↔Pod / 同节点与跨节点 Pod↔Pod / Pod→VIP:6443 全部可达**；CoreDNS Ready N/N 且 `nslookup kubernetes.default.svc.cluster.local`=10.96.0.1；`get pods -A` 无 CrashLoopBackOff；master 污点/标签读回；二次 deploy `changed=0`；**零手工补救**；证据落报告（含每次失败项与修复对应）[G14–G25/C25/A28] | T043,T044,T045,T046,T047,T049,T050,T051 | 真机 e2e + 功能面脚本 + 报告 | strict |

## 增量任务（v1.31 生产可用二期）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T049 | done | Cilium 数据面连通根因修复（host↔Pod / Pod↔Pod / Pod→VIP） | `roles/cilium/`, `inventory/group_vars/all/main.yml`, `docs/usage.md`, `tests/`, `docs/harness/state/contracts/T049.md` | 真机 4 节点：每台 `host→本机 Pod` 与 `Pod→本节点 host` 双向可达；同节点 + 跨节点 Pod↔Pod TCP 可达；CoreDNS Ready N/N；Pod 内 `nslookup kubernetes.default.svc.cluster.local`=10.96.0.1；Pod→`https://10.0.0.100:6443` 非超时；`cilium-dbg monitor --type drop` 无持续丢包；根因写入契约（含复现命令与对照证据）；修复走变量化配置（**不改端口/VIP 口径、不手工改主机作为默认路径**）；二次 deploy `changed=0` [G22/G24/R9/C28/A28/A31] | T046 | TDD 静态断言 + 真机最小复现/对照（attach/routing/rp_filter/版本二分）+ 功能面脚本 + 牙齿 | strict |
| T050 | done | 部署完整性门禁（清单枚举 + 配置键校验 + verify 可诊断） | `roles/cilium/`, `playbooks/verify.yml`, `tests/`, `docs/usage.md`, `docs/harness/state/contracts/T050.md` | 完整性清单测试逐项断言（SA/RBAC/CRD/ConfigMap/DS/Deployment；cilium-cni、conflist、kubectl、节点二进制）；删除任一项判红；ConfigMap 键全部为 agent 真实 flag（点号/未知键判红，校验方式可复现）；配置变更→重启→Ready 证据链存在（不重启判红）；`verify` 失败信息含缺失项与修复提示；`make deploy` 首跑 RC=0、二次 `changed=0` [G23/C26/C27/A29/A30/D17] | T046 | TDD 反向断言（缺组件/错键/不重启逐一判红）+ lint/syntax + 真机最小复验 | normal |
| T051 | done | 干净状态重装入口（确认 + 范围 + 保留 SSH/CA） | `playbooks/reset.yml`（名称可变）, `Makefile`, `docs/usage.md`, `tests/`, `docs/harness/state/contracts/T051.md` | 缺显式确认参数 → 拒绝且零变更；范围可选（all/分组/单机）；清理后 `/etc/ssh`、`/etc/sudoers*`、SSH CA 信任与 CA 私钥仍在；`--check` 零写入；二次执行 `changed=0`；清理后同一 inventory `make deploy` RC=0（可复现）；不删除 inventory/仓库文件 [G25/C29/A32] | T043,T044,T045 | TDD 静态 + 沙箱 + 真机（用户确认范围后）清理→重装 + 牙齿（去确认参数/越界路径→红） | normal |

### 增量任务（v1.32，2026-12-08）— 新增 worker 节点接入现有集群

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T052 | done | 新增 worker 节点接入现有集群（add-node 实证） | `playbooks/add-node.yml`（按需）, `docs/usage.md`, `tests/add-node/`（按需）, `docs/harness/state/contracts/T052.md` | 在不重建现有集群前提下新增 1 台 worker：inventory 新增主机后 `add-node.yml -l <new-node>` RC=0；`kubectl get node <new-node>` Ready（非 control-plane）；Cilium/CoreDNS 正常；新节点 Pod 可解析 DNS 且可达 `https://k8s_vip:k8s_apiserver_port`；二次执行 changed=0；既有 4 节点 Ready、既有 Pod 无异常重启；不重建/轮换 CA、不影响既有节点。无真实新主机则给出沙箱/静态证据并标记受限未验（不宣称 PASS）[G26/C24/C30/C31/A33/D18] | T048 | 沙箱/静态回归 + 真机 add-node（有新主机时）+ 幂等二次 + 牙齿 | normal |

### 增量任务（v1.33，2026-12-08）— Makefile 运维入口收拢

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T053 | done | Makefile 收拢 SSH CA/部署/加节点/证书续签入口 + 消歧提醒 | `Makefile`, `README.md`（按需）, `docs/usage.md`（按需）, `tests/`（静态断言） | `make help` 暴露 `ssh-ca`/`ssh-cert-renew`/`deploy`/`add-node`/`pki-check`/`pki-renew`；`add-node` 无 `NODE` 时失败并打印提醒：`ip route replace <k8s_vip>/32 dev <k8s_vip_interface>`+`admin.conf` 拷贝是“长期外部主机 kubectl 访问 VIP”手工前置，**不是**新 worker 注册前提，add-node 自动处理节点侧 admin.conf/VIP 路由；`ssh-ca`/`pki-renew` 含安全提醒；Makefile 仅薄封装不改 playbook 语义；lint/syntax/静态测试通过 [G27/C32/C33/A34/A35/A36/D19] | T052 | 静态断言 + `make -n`/help 检查 + lint/syntax | normal |

### 增量任务（v1.34，2026-12-08）— ssh-ca 首次引导透传

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T054 | done | make ssh-ca 支持首次引导（LIMIT/EXTRA 透传 + 提醒） | `Makefile`, `tests/t053` 或 `tests/t054`（静态断言）, `docs/usage.md`（按需） | `make ssh-ca` 支持 `LIMIT=`（`-l`）与 `EXTRA='...'` 透传（可用于 `-e ansible_user=root --ask-pass`）；不接收明文密码变量；help/提醒含首次引导示例与“不入库”说明；不改 playbook 语义；静态测试/牙齿通过 [G28/C32/C34/A37/A38/A39] | T053 | 静态断言 + `make -n`/行为检查 + lint/syntax | normal |

### 增量任务（v1.35，2026-12-08）— ssh-ca 首次引导一键参数

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T056 | done | make ssh-ca BOOTSTRAP=root 一键首次引导 | `Makefile`, `tests/`（静态断言）, `docs/usage.md`（按需） | `make ssh-ca BOOTSTRAP=root` 自动附加 `-e ansible_user=root --ask-pass`（可与 `LIMIT/EXTRA` 组合）；不记录密码；默认行为不变；提醒含用法 [G29/C34/A40/A41] | T054 | 静态断言 + `make -n`/行为检查 | normal |

### 增量任务（v1.36，2026-12-08）— README/USAGE 文档收拢

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T057 | done | README 精简 + Makefile 用法收拢，细节归位 USAGE.md | `README.md`, `docs/usage.md`（按需） | README 含项目简介+Makefile 常用命令（含 `make ssh-ca ... BOOTSTRAP=root`/LIMIT 示例）+链接到 usage；详细运维细节在 usage；不丢关键消歧；lint/syntax 不回归 [G30/C33/C35/A42/A43/A44] | T056 | 静态检查 + 链接/内容断言 + lint | normal |

### 增量任务（v1.37，2026-12-08）— 生产硬化优化（代码级审计 P0-P2）

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T058 | done | P0 apiserver secrets at-rest 加密 | `roles/kube-apiserver/`（defaults/tasks/templates）、`docs/usage.md`、`tests/`（静态） | apiserver 启用 `--encryption-provider-config`（可配，默认开启）；权威机渲染 encryption config（0600，含 aescbc+identity 兜底）；密钥不入库；静态测试断言参数/模板/权限/默认值；lint/syntax 通过 [G31/C36/C37/D20/A45] | T057 | 静态断言 + lint/syntax | normal |
| T059 | done | P0 apiserver 审计日志与策略 | `roles/kube-apiserver/`、`docs/usage.md`、`tests/` | 默认开启 audit policy+log（`--audit-policy-file`、`--audit-log-path`、maxage/maxsize/maxbackup 可配）；policy 模板与日志目录权限受管；静态测试断言；lint/syntax 通过 [G31/C36/D21/A46] | T058 | 静态断言 + lint/syntax | normal |
| T060 | done | P1 kube-proxy 最小权限 kubeconfig | `roles/kube-proxy/`、`roles/pki/` 或 kubeconfig 生成位置（按现有结构）、`docs/usage.md`、`tests/` | kube-proxy 默认不再使用 admin.conf；使用专用 `system:kube-proxy` 客户端证书/kubeconfig（0600）+ 最小 RBAC；静态测试断言默认 source/渲染/RBAC；lint/syntax 通过 [G32/C36/D22/A47] | T059 | 静态断言 + lint/syntax | normal |
| T061 | done | P1 CoreDNS 去 admin 凭据（in-cluster SA） | `roles/cluster-addons/`（templates/tasks/defaults）、`docs/usage.md`、`tests/` | 默认 CoreDNS 不挂载 admin kubeconfig，走 in-cluster ServiceAccount+ClusterRole；保留受控排障回退开关（默认关）；静态测试断言默认模板无 admin.conf 引用；lint/syntax 通过 [G32/C36/D22/A48] | T060 | 静态断言 + lint/syntax | normal |
| T062 | done | P1 apiserver 显式 kubelet CA 校验 | `roles/kube-apiserver/`、`tests/` | apiserver 配置含 `--kubelet-certificate-authority` 指向集群 CA（可配但默认启用）；静态测试断言；lint/syntax 通过 [G32/C36/A49] | T059 | 静态断言 + lint/syntax | normal |
| T063 | done | P1 证书续签闭环（检查->续签->分发->重启） | `roles/pki/`、`playbooks/`、`Makefile`、`docs/usage.md`、`tests/` | `make pki-renew`/playbook 覆盖受影响组件重启/分发清单（apiserver/etcd/kubelet/kube-proxy 等按实际影响）；幂等；静态测试断言目标/步骤存在；docs 给出可执行流程 [G33/C36/A50] | T058 | 静态断言 + lint/syntax | normal |
| T064 | done | P1 PodSecurity/Admission 基线可配置 | `roles/kube-apiserver/`（admission 配置/模板）、`docs/usage.md`、`tests/` | Admission plugins 可配并含安全默认（至少 `NodeRestriction` 保留；PodSecurity 可配/默认策略明确）；policy/配置模板受管；静态测试断言；lint/syntax 通过 [G33/C36/A51] | T059 | 静态断言 + lint/syntax | normal |
| T065 | done | P2 日志轮转与 systemd 资源护栏（可配置） | `roles/*`（相关 systemd/journald/logrotate）、`docs/usage.md`、`tests/` | 提供可选 journald/logrotate 或等价轮转配置与 systemd 资源护栏变量（默认保守、不破坏现有）；静态测试断言关键配置/默认值；docs 说明 [G34/C36/A52] | T059 | 静态断言 + lint/syntax | normal |
| T066 | in-progress | P2 升级 drain/cordon + etcd 备份/恢复入口 + 验收清单 | `roles/upgrade/`、`playbooks/`、`Makefile`、`docs/usage.md`、`tests/` | 升级支持可选 drain/cordon/uncordon（默认关，超时/参数可配）；提供独立 etcd 备份/恢复入口（playbook/make）；`docs/` 提供真实多机生产验收清单与留痕模板（不声称未实测通过）；静态测试断言 [G34/C36/C39/D23/A52/A53] | T063 | 静态断言 + lint/syntax | normal · **r3 FAIL**（`reports/T066-r3.md`；**r2 B3-1 CLOSED** + B1/B2/B4 CLOSED + B3 no-overwrite PASS；blocking **F1 `.db` rename-aside `mv` rollback loses original `.db`** + **F2 `.sha256` rename-aside `mv` rollback loses original `.sha256`**；major **F3 failed-stage `.tmp` / `.tmp.sha256` cleanup + sensitive temp residue**；failed stages originals byte-identical but `.tmp*` not cleaned; failed rename-aside replacement can lose originals; repo gates all green **343/21/22 + lint/syntax 13/13 + vars-doc 1050**；teeth 3 restore clean；real cluster `UNVERIFIED`）；next `fix r3` |

## 依赖与并行

```
T001 ─┬─ T002 ─┐
      └─ T003 ─┴─ T004 ─┬─ T005 ─┐
                        │         ├─ T007 ──┐
              T002 ─────┴─ T006 ──┘         │
                        └─ T008 ─── T009 ───┴─ T010 ── T011 ── T012 ─┬─ T013 ──────────────┐
                                                                     ├─ T014 ─┬─ T015 ─┬───┼─ T016
                                                                     │        │       └─ T019 ─┤
                                                                     │        └─ T018 ─────┤
                                                                     └─ T017 ──────────────┘
```

- 起点即可并行：**T002 与 T003**（均只依赖 T001）。
- T005 与 T008 在 T004 后可并行（etcd vs 运行时，互不依赖）。
- T006 只依赖 T002/T003，可与 T005 并行，但必须在 T007 之前完成。
- T013 / T014 / T017 在 T012 后三者并行。
- **T017 / T018 / T019 是 T016 的强制门禁**（real 模式假绿、加节点零影响空值、升级测试假绿都会让 A16 失去意义）。
- 无环（已按拓扑序排列）。

## 关键路径

`T001 → T002 → T003 → T004 → T006 → T007 → T008 → T009 → T010 → T011 → T012 → T014 → T015 → T016`

（T005 与 T006 并行，取较长的 T006 分支；T013、T017、T018、T019 为旁路，由 T016 收敛。）

> 真实部署闭环（v1.18）：**T022 → T023（master 彻底非 Node）→ T024（PKI 集群一致性）**；T024 以真机
> `make deploy INVENTORY=inventory/hosts.ini` **rc=0** 与 etcd 健康收尾。
>
> 混合拓扑闭环（v1.21）：**T027（拓扑开关+运行时）→ T028（污点/调度隔离）→ T029（双拓扑回归 + 端到端验收）**；
> 以默认 `hybrid` 与 `control-plane-only` 两种模式各自真机 `make deploy` rc=0 + 幂等 `changed=0` 收尾。
>
> 生产硬化闭环（v1.37，基于代码审计）：**T058（P0 加密）→ T059（P0 审计）→（T060/T062/T064/T065 可并行，依赖T059）→ T061（依赖T060）→ T063（依赖T058）→ T066（依赖T063）**。
> 先关 P0，再去超权凭据/显式校验，再补生命周期/准入/运维基线。**不改 CNI 已收敛口径与 VIP/端口口径。**

## 里程碑

| 里程碑 | 达成条件 | 任务 |
| --- | --- | --- |
| M1 骨架可用 | lint/syntax 通过、目录与变量约定固定 | T001 |
| M2 基础能力就绪 | 主机准备、制品分发、PKI 三件套可独立验证 | T002–T004 |
| M3 控制面 HA 就绪 | etcd 集群 + VIP 漂移 + 三组件可跑 | T005–T007 |
| M4 单节点可加入集群 | 运行时/kubelet/kube-proxy 就绪 | T008–T009 |
| M5 集群可用（Ready） | CNI 通、DNS 通、冒烟全绿（sandbox 全链路可判定；真机项受限声明） | T010–T012 |
| M6 需求闭环 | 仅落 node、加节点、升级回滚全部实证 | T013–T015 |
| M7 交付 | 冒烟 real 反证（T017）+ 加节点零影响空值显式失败（T018）+ 升级测试无假绿（T019）→ 端到端可从干净环境复现 + 文档完整 | T016, T017, T018, T019 |
| M8 真实部署闭环（v1.18） | master 彻底非 Node + 三 master PKI 一致 + etcd 健康 + 真机 `make deploy` rc=0 | T022, T023, T024 |
| M9 生产可用（v1.31） | 干净状态一条命令 RC=0 + 功能面（DNS/API/跨节点）全 PASS + 二次 changed=0 + 零手工补救 | T046, T049, T050, T051, T048 |

## 备注与已知限制

- **T038/T039 评估遗留（r1 PASS，非阻塞，见 `reports/T038T039-r1.md`）**：
  - `ssh_ca_keygen_bin` 目前只用于探测，生成命令仍写死 `ssh-keygen`；改了该变量不会改变实际执行的二进制（如需支持非 PATH 安装，需让生成任务也用该变量）。
  - 仅缺公钥而私钥存在时，走通用 lookup 报错（rc=2，仍 fail fast，但诊断不如其它分支清晰）。
  - `inventory/group_vars/all/main.yml` 固定 `ssh_ca_user: zhangsan`；换环境需覆盖（root 引导场景语义正确）。
  - 真机项已验（2026-12-07）：对 4 台节点执行 `playbooks/ssh-ca.yml`（`ssh_ca_keygen=true`，root 引导），
    二次运行 `changed=0`；签发证书后 `ssh zhangsan@<node>` 免密 + `sudo -n` 免密提权均通过，`ansible ping` 4/4。

- **验证环境（v1.2 勘定，影响 T005/T006/T008/T014/T015/T016）**：PID1 = systemd（`is-system-running` = running）、**免密 sudo 可用**；但 docker **registry 不可达**（`docker pull` i/o timeout，无镜像）、`molecule`/`testinfra`/`ansible-lint` 不可安装。
  因此表中「molecule / docker / libvirt」类**测试方式当前不可执行**：这类任务一律改为「**可执行部分真实跑 + 不可执行部分显式受限 + 给出真机复验步骤**」；
  **验收摘要不因此弱化**，只是把验证拆成「已验 / 受限未验」两栏如实标注（对应 spec C13 / R1）。
- **主机级变更禁令**：虽然具备 root（免密 sudo）与 systemd，但本机是共享开发机，**禁止**执行 `swapoff`/`sysctl --system`/改主机名/装包等破坏性变更；
  这类效果一律按受限项处理，需在真机/VM 复验。
- 若环境无 libvirt/多 VM：T005/T006 的「故障漂移」、T014/T015 的端到端需以容器近似完成，**必须在契约与评估报告中显式声明局限**（对应 spec R1），不得声称等价于真实 HA。
- 容器近似无法验证内核相关的 Cilium 数据面能力（spec R4），需在文档的已知限制中列出。
- **套件成本（v1.10）**：`test-e2e`/`test-taints`/`test-add-node`/`test-upgrade` 均已挂入 `make test`；
  已实测 **15 套件 = 2473** 断言（T015 实测 `rc=0` / 4899s；taints ~5.5、add-node ~15.3、upgrade ~11.5 分钟）；
  T017/T018/T019 后 e2e 31 → **59**、add-node 231 → **276**、upgrade 268 → **305**，
  全量预期 **16 套件 / 2583**（**未重跑**）。sandbox 模式固定 3 条 SKIP（系统 Pod / kube-dns / 跨节点），
  **SKIP 不得计入 PASS**（spec C14）；real 模式必须在无集群/错 kubeconfig 下反证会 `FAIL`（T017）。
- QAgate 一律 `normal`：每条验收都是可判定命令，无需降级为阶段末统一评估。
- 允许在契约中微调交付物文件名/位置，但**验收摘要不得弱化**；若需弱化，必须回到 Planner 修订 roadmap。
