# 规格（spec.md）· k8s 二进制 Ansible 部署

> 状态：**已定稿（v1.31，Planner，2026-12-08）**。层级：产品 / 高层架构。**不含实现细节**（目录名、变量名、逐行任务由 Generator 决定）。
> 上游：根 `README.md`（需求原文现归档于 `docs/init.md`）。下游：`roadmap.md`、`contracts/T00N.md`。
> 覆盖标记：每条 README 要求后标注其落点任务（`→ T0NN`）。
>
> **变更记录**
> - v1.31（2026-12-08）：真机连续 4 轮验收（第 4–7 次 `make deploy`）暴露同一类系统性问题——**"配置写全了但行为没生效 / 组件缺一块"**：
>   ①`control-plane` 仍写 bridge conflist；②Cilium ConfigMap 用 Helm 点号键被 agent 当未知 flag 静默忽略；
>   ③`install-cni` 只写配置、不装二进制（缺 `install-cni-binaries` initContainer）；④配置变更后未重启 DaemonSet；
>   ⑤CNI 就位后 **Pod 数据面仍整体不通**（host↔Pod、Pod↔Pod、Pod→VIP 全失败，CoreDNS 因此 CrashLoop）。
>   用户（2026-12-08）新增硬要求：**改完必须真正生产可用，不得每轮部署缺组件/工具而致集群不可用**。
>   新增 **G22–G25 / C25–C29 / A28–A32 / R9–R10 / D15–D17**，修订 **T046**（只保留 CNI 接管），
>   新增 **T049（数据面根因）/ T050（完整性门禁）/ T051（干净状态重装）**，并以 **T048** 做最终功能面验收；任务数 51。
> - v1.26（2026-12-03）：用户实测加节点 `playbooks/add-node.yml -l k8s-node-02` 在新节点无 CA 时 fail-fast
>   （`缺少集群 CA 证书`），要求人工预分发，违背 README「只对新节点执行」的一条命令承诺。新增 **C24 / A27 / D14 / T034**：
>   add-node 从 PKI 权威机取得既有 CA 并签发/分发 kubelet 凭据，worker 不落 CA 私钥；任务数 34。
> - v1.25（2026-12-02）：补充需求——明确 **K8s 集群证书有效期与续签支持**。现状：PKI CA/leaf 默认 3650 天，
>   `pki_renew_before_seconds=2592000`（30天）窗口内 converge 可重签，`pki_force_regen=true` 可强制重签；但缺少显式检查/续签入口与运维文档。
>   新增 **C23 / A26 / D13 / T033**；任务数 33。
> - v1.24（2026-12-02）：补充需求——定义 **SSH 用户证书签发/续签受控流程**。T031 仅覆盖节点侧 CA 信任，不管理用户证书有效期；
>   v1.24 补齐签发/续签流程规范与可审计工具入口（CA 私钥仍仓库外）。新增 **C22 / A25 / D12 / T032**；任务数 32。
> - v1.23（2026-12-02）：补充需求——新增 **SSH CA 免密登录 + 免密提权用户** role。通过 SSH User CA 信任机制让授权用户
>   免密登录 k8s 集群节点，并配置受控的免密提权（sudo）运维用户；私钥/CA 私钥不入库。新增 **C21 / A24 / D11** 与 **T031**；
>   任务数 31。
> - v1.22（2026-12-02）：补充需求——**证书生成与制品解压的基础工具依赖**。PKI 依赖 `openssl`，二进制制品解压依赖
>   `tar`/`unzip`（按 OS 包名可配置，如 RHEL `tar.x86_64`/`unzip.x86_64`）。新增 **C20 / A23 / D10** 与 **T030**：
>   base/prereq 统一安装并校验这些工具，缺失时 fail fast 给出可诊断信息；幂等、支持 RedHat/Debian 包名映射；任务数 30。
> - v1.21（2026-12-01）：**用户决策 C——改为混合拓扑**（取代 v1.18 决策 B）。默认 `k8s_topology: hybrid`：
>   master 兼作 Node，`control-plane` play **显式装配** `containerd`/`kubelet`/`kube-proxy`（kubelet 凭据由 PKI 权威机
>   签发/分发），并写 `node-role.kubernetes.io/control-plane` 标签 + `NoSchedule` 污点，业务仍只落 `[k8s_node]`。
>   `control-plane-only` 保留为可选模式（v1.19 行为不回退）。改写 **C4 / C17 / A13 / A19 / D6**，新增 **A22 / D9**
>   与 **T027–T029**：拓扑开关与运行时装配、污点与调度隔离、双拓扑回归+端到端验收；任务数 29。
> - v1.20（2026-11-30）：用户清理全部 k8s 组件后**手动重装**，`make deploy` 永久卡在
>   `etcd:service | 启用并启动 etcd`（master-02 `systemctl start etcd.service` 持续 `activating (start)` 超 10 分钟）。
>   根因：unit 模板写死 `Type=notify` + `TimeoutStartSec=0`（无限等待），冷启动（空数据目录、peer 未就绪）时 etcd
>   不发 READY → systemd 永久等待 → playbook 卡死。新增 **C19 / A21 / D8 / T026**：etcd 服务启动必须可终止、有界，
>   失败要 fail fast 可诊断，不得无限挂起；任务数 26。
> - v1.19（2026-11-30）：用户真机复跑后发现 **`containerd` 仍安装在三台 master**（`playbooks/control-plane.yml` 的 roles 含
>   `containerd`，实测三 master `containerd active`），违反决策 B「master 只装控制面必要组件」。v1.18 的 C17/A19/D6 只点名了
>   `kubelet`/`kube-proxy`，漏列 CRI 运行时 `containerd`（含 CNI plugins）。本次显式把 `containerd` 归入 node 组件：
>   修订 **C17 / A19 / D6**，新增 **T025**（control-plane 不编排 containerd，master 历史残留幂等 stop/disable）。任务数 25。
> - v1.18（2026-11-30）：**用户决策 B——master 彻底非 Node**（master 只装控制面必要组件，node 只装 node 必要组件）。
>   改写 **C4 / C17 / A13 / A19 / D6**：标准拓扑 master 不注册为 Node、不等待/写入 master 污点，taints 仅用于显式混合拓扑。
>   另新增 **C18 / A20 / D7**（PKI 集群一致性）与 **T024**：T023 真机复跑实测三 master 的
>   `kubernetes-ca`/`etcd-ca`/`front-proxy-ca` 指纹互不相同（etcd peer `tls: bad certificate`、API 不可用），
>   属既有真实部署缺陷，必须收口后 `make deploy` 才能 rc=0。任务数 24。
> - v1.17（2026-11-27）：用户要求优化实测 bug（`make deploy` 在 master 报缺 kubelet 证书 → rc=2）→ 新增控制面组件归属
>   约束 **C17** / 验收 **A19** / 决策 **D6**，落点 **T023**；v1.16 保持不变，任务数 23。
> - v1.16（2026-11-27）：新增**真实部署环境项**（用户 real run 反馈：`make deploy INVENTORY=inventory/hosts.ini`
>   keepalived/haproxy/kubelet 实跑）。决策 **C16**；验收/落点 **T022**；spec v1.15/MIT 保持，roadmap 任务数 22。
> - v1.15（2026-11-27）：新增**开源协议 MIT**（用户补充）。
>   决策 **D5**：项目采用 **MIT**；版权归属 `laazua`（2026）。新增验收 **A18**（LICENSE/MIT 文本存在且内容正确、
>   `README.md` 含许可声明）并落点 **T021**；T001–T020 保持现有进度（T020 在 BUILDING 承载中），新增任务计划 21。
> - v1.14（2026-11-26）：新增「**执行身份模型**」需求（用户补充：以普通用户 `zhangsan` 免密 SSH +
>   免密 sudo 运维各节点）。新增 C15 / A17 / D4，落点 **T020**；其余需求与已验收结论不变。
>   **已核现状**：5 个入口 play 均为 play 级 `become: true`，无 `/root` 硬编码、无显式 `sudo`/`su`，
>   故非 root 用户 + 免密 sudo 可直接工作；待补的是示例/文档、静态守卫与一次真实 become 实测。
> - v1.13（2026-11-25）：T016 r1 = PASS（accepted），**19/19 任务完成，项目 DONE**，需求未变更。
>   补录最终验收口径：①端到端全流程 `tests/e2e/full_flow.sh` 两次独立运行 **310/0/2**（归一化 diff 0 行），
>   `--static-only` 103/0，SKIP=2 单列不计 PASS（C14 维持）；②「验证方式」再确认——受限项（系统 Pod
>   Running、真机多节点/多成员 etcd）仍按 R1 声明 + 给定真机步骤，**不表述为已验证**；③新增约束：
>   同一宿主全流程脚本**不得并发运行**（共用固定端口与按进程名清理，实测互杀 → 假红），
>   复现与 CI 须独占；④文档口径：`docs/usage.md` 12 节、`docs/variables.md` 与 defaults 双向一致（886 变量）。
> - v1.12（2026-11-21）：T019 r1 = PASS（accepted）后补录——①A15 的「证据口径」细化：制品 sha256/版本
>   断言必须**真实执行**（不得在备份阶段早退）、回滚证据必须取**任务结果行**（`changed:`，不得被
>   `skipping:` 命中）、`upgrade_needed=false` 时不得裁剪旧备份；②预期成本更新为
>   **16 套件 / 2583 断言**（upgrade 268→305；**未实跑全量**，以 lint + control-plane 269/0 + node 291/0 替代）；
>   ③r1 的 D1–D3 MINOR 记为 T016 顺手修（`task_status` 依赖 default callback、D5 负例仅在 fake 根、全量未跑）。
> - v1.11（2026-11-20）：T018 r1 = PASS（accepted）后补录——①A14 判定补强为「**零影响快照逐键有载荷**
>   （空值/哨兵/缺键显式 FAIL，禁止空==空）、**证书幂等为内容级**（CA/证书/私钥 sha256 基线；leaf 篡改
>   自愈、CA 被替换显式失败）、`--check` 零写入」；②预期成本更新为 **16 套件 / 2546 断言**
>   （add-node 231→276；**未实跑全量**，以 lint + e2e 59/0 + node 291/0 替代）；③r1 的 D1–D3 MINOR
>   记为 T016 顺手修（D6 静态断言无牙齿、自愈后需重启 kubelet 文档化、全量未跑）。
> - v1.10（2026-11-19）：T017 r1 = PASS（accepted）后补录——①A12 判定细化为「缺值 `rc=2` 立即退出、
>   real 模式 API 不可达/查询空集一律 FAIL（禁止 `0/0` 恒真）、`--image` Job 被拒不得降级 SKIP、
>   清理失败影响 `RESULT`、SKIP 恰好 3 条且不计 PASS」；②e2e 契约套件由 31 条增至 **59 条**；
>   ③全量预期 **16 套件 / 2501 断言**（**未实跑**，T017 仅改动 `tests/e2e/`，以 lint + taints + add-node
>   回归替代）；④T017 r1 的 D1–D5 MINOR 记为 T016 顺手修。
> - v1.9（2026-11-18）：T015 r1 = PASS（accepted）后补录——①A15 判定细化为「备份可校验（etcd
>   `snapshot status`）+ 运行中 apiserver `/version` 真实变更 + `snapshot restore` 回滚 + 二次
>   `changed=0`」；②全量成本更新为 **15 套件 / 2473 断言 / ~81 分 39 秒（4899s）**（新增
>   `tests/upgrade` 268、SKIP=2）；③T015 r1 的 D1 MAJOR（E7/E8 制品 sha/版本断言被前置失败短路）
>   + D2–D8 新增 **T019** 关闭，作为 T016 前置。
> - v1.8（2026-11-17）：T014 r1 = PASS（accepted）后补录——①A14 判定细化为「真实 kubelet 注册 +
>   既有节点零影响（PID/启动时间/内容哈希/Node UID 不变）+ 二次 `changed=0`」，系统 Pod 按无镜像范式受限；
>   ②全量成本更新为 **14 套件 / 2205 断言 / ~71 分钟（4284s）**（新增 `tests/add-node` 231）；
>   ③T014 r1 的 D1/D2 MAJOR（零影响快照空值不显式失败、证书幂等仅「文件存在」短路）新增 **T018** 关闭，
>   作为 T016 前置。
> - v1.7（2026-11-13）：T013 r1 FAIL → r2 PASS（accepted）后补录——①全量 `make test` 成本更新为
>   **~61 分 33 秒/次（3693s）、13 套件 / 1974 断言**（新增 `tests/taints` 175）；②A13 判定细化为
>   「真实 scheduler 绑定」而非 Pod Running（无镜像）；③记录 r2 遗留 MINOR（A4 只查工作区、
>   `hosts.example` 指向 `hosts.ini`、kubectl 路径说明、role 缺失时哈希断言恒真）→ T016 收口。
> - v1.6（2026-11-12）：T012 r1 = PASS（accepted）后补录——①全量 `make test` 成本更新为
>   **~56 分钟/次（12 套件 / 1799 断言）**，新增 `tests/e2e`（`make test-e2e` ≈ 5.4 分钟）；
>   ②新增 **C14「冒烟输出与 SKIP 语义」**：受限项必须显式 `SKIP`、`SKIP` 不计入 `PASS`、
>   `--mode real` 不得把「空集/无输出」判为通过；③T012 报告 D1–D3（real 模式假绿、Job 降级 SKIP、
>   缺参死循环）定为 **T016 前必须关闭**，新增任务 **T017** 承载；④新增风险 R7（冒烟假绿）。
> - v1.5（2026-11-06）：T009 r1 评估暴露「测试断言全局宿主状态」类 flaky 后，新增**测试卫生硬约束**
>   （适用于全部后续任务，T010 起强制）：①**禁止断言与被测对象无关的全局系统状态**
>   （如整机监听端口/进程列表/全量内核参数）；快照必须**收敛到本任务拥有的资源**
>   （本任务端口、本任务 unit、本任务目录、本任务 iptables 链/规则）。②任何外部命令采集
>   必须有**空值重试 + 耗尽显式失败**，失败时**落 diff/原始输出**，不得静默当作「状态变化」。
>   ③**flaky 即缺陷**：同一套件连跑出现随机红（即使 <20%）一律判测试不达标，不得以「重跑通过」结案。
> - v1.4（2026-11-03）：T008 通过后补录——全量套件成本更新为 **~39 分钟/次（8 套件/1096 断言）**；
>   新增 **R1「无镜像验收范式」**（T009 起强制：不得以起 Pod/拉镜像作为唯一验收）；
>   记录一次 **角色隔离降级**（子代理限流导致主会话兼任评估者）。
> - v1.3（2026-10-24）：补录已勘明的**可验证能力**与**成本**——`ip netns` 可用（可做真实 VRRP/LB 验证）；
>   `haproxy`/`keepalived` 通过解包 RPM 使用（未装入系统）；全量测试套件已增至 ~30 分钟/次。
> - v1.2（2026-10-19）：按评估报告 `T002-r1` 的 D4 更正 R1 环境事实——**PID1 是 systemd、免密 sudo 可用**，
>   限制改为「禁止在共享开发机做破坏性主机级变更」+「registry 不可达导致无容器/VM」。
> - v1.1（2026-10-19）：① 归档 C10/A1 静态门禁（`ansible-lint` 环境不可得 → `--syntax-check` + `yamllint`）；
>   ② 新增 C13「验收可执行性 / 受限声明」；③ 细化 R1。
> - v1（2026-10-16）：初版定稿，覆盖 README 全部要求。

---

## 1. 目标（Goals）

| # | 目标（源自 README） | 落点 |
| --- | --- | --- |
| G1 | 以**二进制形式**部署 k8s 集群的**脚本化**方案（非 kubeadm、非包管理） | T007/T008 → T012 |
| G2 | **通用部署 · 任意 k8s 版本**：仅改配置即可切换版本 | T003/T007/T008（版本变量化） |
| G3 | **通用部署 · 任意 Linux 发行版**：主流发行版开箱可用 | T002（按 os_family 分支） |
| G4 | 交付的**项目结构为 Ansible role 形式** | T001（骨架）+ 全程 |
| G5 | **CRI = containerd** | T008 |
| G6 | **CNI = Cilium** | T010 |
| G7 | **master 高可用**（≥3 控制面 + apiserver VIP/LB + 奇数 etcd） | T005/T006/T007 |
| G8 | **业务工作负载只允许落在 node 节点** | T013 |
| G9 | **可方便新增节点**（不改动既有集群） | T014 |
| G10 | **可升级集群版本**（并有回滚路径） | T015 |
| G11 | 下载二进制/依赖时**支持代理设置**（网络受限环境可部署） | T003 |
| G12 | 开发过程采用 **TDD**（先测试后实现） | 全部任务（硬门禁） |
| G13 | 交付一套可直接使用的 **AI agent 驱动 harness**（三角色 + 上下文驱动 + token 经济） | **已满足**（`AGENTS.md` + `docs/harness/` 已存在）；本 spec 不重复规划 |

> 注：G13 属 README「harness 系统」章节，仓库中已实现。本 roadmap 只规划 G1–G12 的**产品实现**；
> 若后续发现 harness 缺陷，以**新任务**追加，而非混入本 roadmap。

## 2. 非目标（Non-Goals）

- **N1** 不使用 kubeadm / k3s / k0s / 发行版包管理器部署核心组件（明确走二进制 + systemd）。
- **N2** 不负责基础设施制备（不创建 VM、不配交换机/防火墙、不做云 provider 资源编排）。
- **N3** 不交付业务应用、CI/CD、监控/日志栈（Prometheus/ELK 等）——仅保证其**可被调度到 node**。
- **N4** 不提供 GUI / 控制台 / Operator 化集群生命周期管理。
- **N5** 不支持非 Linux 主机；Windows 节点不在范围。
- **N6** 不做 k8s 大版本（major）跨代升级的保证（默认只保证 minor 内/相邻 minor）。
- **N7** 不做多集群联邦、Service Mesh 应用层配置。

## 3. 约束（Constraints）

**C-功能**
1. 任意 k8s 版本：目标支持 k8s **≥ v1.24**（CRI 直连 containerd，无 dockershim 依赖）；版本、二进制 URL、sha256 全部可配置。
2. 任意发行版：**一级支持** RedHat 家族（RHEL/CentOS/Rocky/Alma）与 Debian 家族（Ubuntu/Debian）；其余发行版「尽力而为」，差异点必须在文档声明。
3. 高可用：控制面 ≥3；etcd 成员数**奇数**（默认 3）；apiserver 前有 **VIP**。
4. 调度（v1.21 改写，用户决策 C）：默认**混合拓扑**——master 同时是 Node：由 `control-plane` play **显式装配**
   `containerd`/`kubelet`/`kube-proxy`，并为 master 写 `node-role.kubernetes.io/control-plane` 角色标签与
   `:NoSchedule` 污点；业务**只能**落到 `[k8s_node]`（无 toleration 的工作负载不得落 master）。
   `k8s_topology: control-plane-only` 为受支持的可选模式（master 不注册为 Node、不装 kubelet/containerd）。
5. 扩展与升级：加节点与升级都是**独立可重复执行**的入口，且不要求重建集群。
6. 代理：下载路径必须支持 http/https 代理与 no_proxy，并在代理不可达时给出明确失败信息。

**C-工程**
7. **TDD 强制**：每个任务先提交失败的测试，再提交实现；无测试不得标记完成。
8. **幂等**：任意剧本可重复执行；第二次 `changed=0`（例外须在契约中声明并说明理由）。
9. **可复现**：从干净环境按文档可重跑得到相同结果。
10. **静态质量**：`ansible-playbook --syntax-check` 全通过、`yamllint` 无 error、全部使用 FQCN。
    （**v1.1 归档**：本环境 `ansible-lint` 不可获取，见 `repo-conventions.md` §8；若日后环境可安装，**必须恢复为硬门禁**。）
11. **安全**：密钥/证书/kubeconfig 不入库；证书由 role 生成；apiserver 安全默认（如 `--anonymous-auth=false`、最小授权模式）。
12. **Token 经济**：一个任务一个会话；跨会话只依赖 `state.yaml` + `handoff.md`（harness 铁律）。
13. **验收可执行性（v1.1 新增）**：每条验收必须在**当前环境可执行**。若某项只能真机/VM 验证，契约必须显式标注「受限」并给出真机复验步骤；评估报告不得把「接线断言 / 干跑」表述为「已验证生效」（对应 R1）。
14. **冒烟输出与 SKIP 语义（v1.6 新增，T012 起适用）**：集群级验收脚本必须用机器可读协议输出
    （逐项 `PASS/FAIL/SKIP` + `RESULT/PASS/FAIL/SKIP` 汇总 + 可判定退出码）。
    ① **`SKIP` 不计入 `PASS`**，且受限项条数必须显式可断言（禁止静默吞掉）；
    ② **不得以空集恒真判通过**：前置依赖（API 可达、kubectl 可用、Job 成功创建）失败时必须是 `FAIL`，
    不得因「查询结果为空」而让 `全部 Ready（0/0）` 之类断言成立；
    ③ 环境受限导致的降级（如镜像不可拉）必须与**功能故障**区分：可控的前置失败（如 Job 创建被拒）
    判 `FAIL`，只有环境确实不具备的能力才判 `SKIP` 并写入契约 §5。
15. **执行身份（v1.14 新增，T020 起适用）**：运维入口必须支持「**非 root SSH 用户 + 免密 sudo**」
    （`ansible_user=<普通用户>`，play 级 `become: true` → root），不得要求 root 直连 SSH、
    不得硬编码 `/root` 路径或调用显式 `sudo`/`su`。
    ① `delegate_to` 任务继承 play 级 `become` → **控制端也需 sudo**（或在 inventory 关闭该路径的 become），
    必须在文档写明；
    ② 首次运行以 root 落盘（`/etc/kubernetes`、`/usr/local/bin` 等）后，后续以同一普通用户 +
    `become` 重跑必须 `changed=0`；
    ③ 免密 sudo 不可用时应给出可诊断失败（`ansible_become_password`/`--ask-become-pass` 提示），
    不得静默降级为普通用户执行。
16. **真实部署环境（v1.16 新增，T022 起适用）**：本次实跑 `make deploy INVENTORY=inventory/hosts.ini` 给出：
   ① `group_vars` 必须位于 inventory 同级 `inventory/group_vars/`（Ansible 按 inventory 目录解析
      group_vars；根级 `group_vars/` 在该 inventory 下不生效）——实测根级 `group_vars/` 下 VIP 未定义，
      移入后消失；
   ② haproxy 前端 `k8s_apiserver` 绑定 `k8s_apiserver_port`（默认 6443，privileged port）失败/冲突
      风险：需 root 或 `cap_net_bind_service`，或改用 `haproxy_port`（默认 16443，实测已设）；
   ③ SELinux：`setsebool -P haproxy_connect_any=1`；bind 权限另需满足；
   ④ kubelet 客户端证书/私钥/CA 由 T004/T014 签发流程提供（缺省报明确错误，属预期）。
17. **拓扑与组件归属（v1.21 改写，取代 v1.19 决策 B；T027–T029 起适用）**：拓扑由 `k8s_topology` 显式决定，二值：
   ① `hybrid`（**默认**）：master 兼作 Node——`control-plane` play 显式装配 `containerd`/`kubelet`/`kube-proxy`，
      kubelet 凭据由 PKI 权威机签发/分发（与 node 同流程），master 注册为 Node 且 `Ready`；同时写
      `node-role.kubernetes.io/control-plane` 标签 + `NoSchedule` 污点（幂等 + API 读回校验），业务仍只落 `[k8s_node]`。
   ② `control-plane-only`：master 非 Node——不装/不启 `kubelet`/`kube-proxy`/`containerd`，不等待/不写 master 污点，
      历史残留由 play 幂等 stop/disable（v1.19 行为保留，不得回退）。
   两种模式都必须：`make deploy` rc=0、二次执行 `changed=0`；CNI/DNS 工作负载必须容忍控制面污点
   （Cilium `operator: Exists`、CoreDNS 容忍 `control-plane:NoSchedule`），否则 master 会 NotReady [C17]。
18. **PKI 集群一致性（v1.18 新增，T024 起适用）**：`kubernetes-ca` / `etcd-ca` / `front-proxy-ca` 必须
    **全集群唯一**（所有 master 上同一 CA 指纹），由单一来源生成后分发，禁止每台主机各自生成 CA；
    node 消费的 kubelet 凭据（CA/cert/key）必须由控制面分发到该 node。真实部署实测：三 master 的三个 CA
    指纹互不相同 → etcd peer `tls: bad certificate`、API 不可用 → `make deploy` 无法 rc=0 [C18]。
19. **服务启动的有界性（v1.20 新增，T026 起适用）**：任何由 role 启动的 systemd 服务，其"启动成功"必须有界且可判定；
    对 `Type=notify` 服务必须设置有限 `TimeoutStartSec` 或等价的 READY 等待上界，超时须 **fail fast 并给出可诊断信息**，
    禁止无限等待导致 playbook 永久挂起。冷启动（空数据目录/首次部署、peer 尚未就绪）场景必须能在有限时间内收敛或明确失败 [C19]。
20. **基础工具依赖（v1.22 新增，T030 起适用）**：生成证书必须依赖 `openssl`；解压二进制制品必须依赖 `tar` 与 `unzip`
    （或等价能力，按发行版包名映射，如 RHEL 系 `tar`/`unzip`，Debian 系 `tar`/`unzip`）。工具安装必须**变量化、幂等**，
    在 base/prereq 阶段统一处理；缺失且无法安装时必须 **fail fast** 并给出可诊断信息（工具名、期望包名、检测命令），
    不得延迟到 pki/download 运行中途才报晦涩错误 [C20]。
21. **SSH CA 免密访问（v1.23 新增，T031 起适用）**：项目必须提供独立 role 实现通过 **SSH User CA** 对 k8s 集群节点的
    免密 SSH 登录：节点信任配置的 CA 公钥（`TrustedUserCAKeys`），sshd 配置幂等收敛；同时配置**受控的免密提权运维用户**
    （sudoers，NOPASSWD 可配置范围，默认仅运维用户）。CA 私钥/用户私钥**不入库**，由外部提供或在受控路径生成；缺失必要输入时
    fail fast 并给出可诊断信息 [C21]。
22. **SSH 用户证书签发/续签流程（v1.24 新增，T032 起适用）**：项目必须提供受控的 SSH 用户证书签发/续签流程（文档 +
    可执行入口/脚本或等价 role 工具），明确默认有效期（`-V`）、principals、身份标识（`-I`）、CA 私钥外部路径输入、输出位置与
    权限；支持续签（重新签发）而不要求改节点 TrustedUserCAKeys。CA 私钥**不入库、不复制进仓库**；缺关键输入 fail fast [C22]。
23. **K8s 集群证书有效期与续签（v1.25 新增，T033 起适用）**：项目必须明确 K8s PKI 证书有效期（CA/leaf/SA）与续签机制。
    必须提供可判定的证书有效期检查入口与续签操作流程（文档 + 可执行命令/playbook/脚本）；续签基于既有 pki role 幂等语义
    （过期/续期窗口/强制重签）执行，不得要求手工逐文件改 openssl 命令。续签后关键组件能继续使用新证书（至少给出重载/重启约定）；
    CA 私钥/证书私钥不入库 [C23]。
24. **加节点凭据自举（v1.26 新增，T034 起适用）**：对一台**未持有集群 PKI** 的新 worker，单条
    `playbooks/add-node.yml -l <new-node>` 必须能从既有集群的 PKI 权威机取得/签发并分发本节点 kubelet 凭据
    （集群 CA 证书 + kubelet cert/key），无需人工预拷贝；**CA 私钥不得落到 worker**。必须只消费既有 CA，
    绝不创建/轮换 CA：权威机 CA 缺失时 fail fast 并给出可诊断信息；节点已有有效凭据时保持内容级幂等。
    `preissued` 模式保留为运维预分发路径；`--check` 零写入；既有控制面/节点零影响 [C24]。

## 4. 组件清单（Component Inventory）

| 层 | 组件 | 职责（架构层） |
| --- | --- | --- |
| 基础设施前置 | 主机准备 | 内核模块、sysctl、swap 关闭、时区/chrony、主机名与 hosts、防火墙/SELinux 策略 |
| 制品分发 | 下载与代理 | 按 URL+校验和取二进制/镜像包，支持代理、支持缓存/跳过已存在 |
| 安全 | PKI | 自建 CA 与全部组件证书（apiserver/kubelet/etcd/front-proxy/SA/admin） |
| 数据面 | etcd 集群 | 外部 etcd（二进制 + systemd），奇数成员，健康检查 |
| 高可用 | LB + VIP | apiserver 负载均衡 + 虚拟 IP 漂移（keepalived/haproxy 或 kube-vip） |
| 控制面 | apiserver / controller-manager / scheduler | 二进制 + systemd，经 VIP 暴露 |
| 运行时 | containerd (+runc, CNI plugins) | CRI 端点，systemd cgroup 驱动 |
| 节点 | kubelet / kube-proxy | 节点注册、Pod 生命周期、Service 转发 |
| 网络 | Cilium | Pod 网络、跨节点连通、网络策略 |
| 集群内附加 | CoreDNS / kubeconfig / RBAC | 集群可用性最小集合 |
| 交付物 | Ansible roles + playbooks | site（全量）/ control-plane / node / add-node / upgrade |

## 5. 关键数据流与接口（架构层）

- **配置流**：inventory（分组：控制面/etcd/节点）→ `group_vars`（版本、CIDR、VIP、代理、路径）→ role `defaults` 兜底 → 模板化到组件配置/证书 SAN/systemd unit。
- **部署流**：前置准备 → 制品下载 → PKI → etcd → LB/VIP → 控制面 → 运行时 → kubelet/kube-proxy → CNI → 附加组件 → 冒烟验证。
- **扩展流**：新节点仅需加入 node 分组 → 走「运行时 + kubelet + CNI join」路径，不触碰既有控制面。
- **升级流**：按「控制面 → 节点」顺序滚动替换二进制并重启，保留旧二进制以便回滚。
- **对外接口**（三类使用者接口）：① inventory + 变量（配置面）；② playbook 入口（操作面：安装/加节点/升级）；③ 验证脚本（断言面：集群状态可判定）。

## 6. 验收总纲（Acceptance Outline）

任一条验收都必须是**可判定的命令或明确手工步骤**，不接受「稳定/良好」类描述。

| A# | 验收项 | 判定方式（概要） |
| --- | --- | --- |
| A1 | 骨架与静态质量 | `ansible-playbook --syntax-check` 通过 + `yamllint` 无 error（`ansible-lint` 环境不可得，v1.1 归档；恢复条件见 C10） |
| A2 | 主机准备幂等 | 连跑两次 `changed=0`；内核/sysctl/swap 断言通过 |
| A3 | 制品获取与代理 | 给定 url+sha256 下载校验成功；设代理时请求走代理；重复执行跳过下载 |
| A4 | PKI 正确性 | 各证书 SAN 覆盖 VIP/所有 master/节点名；私钥权限 600；重跑不覆盖有效证书 |
| A5 | etcd 集群 | 3 成员健康，成员列表=3，重启后自愈 |
| A6 | 高可用 | VIP 存在且可漂移；`https://VIP:6443/healthz` 返回 ok |
| A7 | 控制面 | 三组件 systemd active；`kubectl get --raw /healthz` ok；安全默认生效 |
| A8 | 运行时与节点 | `crictl info` 正常；kubelet active；节点 Ready |
| A9 | Service 转发 | ClusterIP 可达 |
| A10 | CNI | `cilium status` healthy；跨节点 Pod 互通 |
| A11 | 附加组件 | CoreDNS Running；集群内 DNS 解析成功 |
| A12 | 集群冒烟 | 一条命令（`tests/e2e/`，输出 `PASS/FAIL/SKIP` + `RESULT` 与退出码）判定：全部节点 Ready；系统 Pod 全 Running；集群内 DNS 解析成功；跨节点 Pod 互通。**健壮性**：`--mode/--image/--kubeconfig` 缺值 `rc=2` 立即退出；real 模式 API 不可达或查询空集一律 `FAIL`（禁止 `0/0` 恒真）；`--image` Job 被拒不得降级 `SKIP`；清理失败必须影响 `RESULT`。`SKIP` 不计入 PASS 且条数可断言（C14） |
| A13 | 调度约束（v1.21 改写） | **默认混合拓扑**：三 master 出现在 `kubectl get nodes` 且 `Ready`，带 `node-role.kubernetes.io/control-plane:NoSchedule` 污点与角色标签（API 读回）；不带 toleration 的工作负载 **0 副本落 master**（真实 kube-scheduler 绑定判定；无镜像时只验 `spec.nodeName`，不要求 Running）；`[k8s_node]` 业务节点仍可正常调度。`k8s_topology=control-plane-only` 时 `get nodes` **不含任何 `[k8s_master]` 主机** |
| A14 | 加节点 | 对新 node 执行剧本后由**真实 kubelet** 注册且 Ready 条件存在；**重复执行 `changed=0`**；既有控制面/节点**零影响**（PID/启动时间/内容哈希/Node UID 不变，且快照**逐键有载荷**：空值/哨兵/缺键显式 FAIL）；**证书幂等为内容级**（sha256 基线；leaf 篡改自愈、CA 被替换显式失败）；`--check` 零写入；系统 Pod 按无镜像范式受限声明 |
| A15 | 升级与回滚 | 升级前自动备份（etcd 快照可 `snapshot status` 校验 + PKI/kubeconfig + sha256）；升级一个 minor 版本后运行中 apiserver `/version` 与 kubelet 版本已变更、节点 Ready 条件存在；按文档回滚（`snapshot restore` + 旧二进制）后版本回旧、`/healthz` ok；已在目标版本重跑 `changed=0`（不得裁剪旧备份）；**测试证据口径**：sha256/版本断言须真实执行、回滚证据取任务结果行 `changed:`（不得被 `skipping:` 命中） |
| A16 | 端到端 | 从干净 inventory 一条命令得到可用 HA 集群，全流程文档可复现 |
| A17 | 执行身份（v1.14 新增） | 普通用户 SSH + 免密 sudo 下可用：5 个入口 play 均 `become: true`；无 `/root` 硬编码、无显式 `sudo`/`su`；`inventory/hosts.example` 与 `docs/usage.md` 给出 `ansible_user`/`ansible_become_*` 配置与「控制端 delegated 任务也需 sudo」说明；沙箱内以该用户对 base role 实跑，首次 `changed>0` 且落盘属主为 root，二次 `changed=0`；缺免密 sudo 时失败信息可诊断（C15） |
| A18 | 开源协议 MIT | `LICENSE` 存在且文本为 MIT；`README.md` 含许可声明 | MIT 文本 + `laazua`（2026） |
| A19 | 拓扑与组件归属（v1.21 改写） | `hybrid`：`control-plane` play 显式含 `containerd`/`kubelet`/`kube-proxy`，真机三 master 三者 active、Node Ready、带污点/标签；`control-plane-only`：不含这些 role、master 三者非 active、`get nodes` 不含 master | 两模式各跑一次真机 `make deploy` rc=0 + 二次 `changed=0`；服务状态与 Node/污点 API 读回 [C17/T027/T028/T029] |
| A20 | PKI 集群一致性（v1.18 新增） | 三 master 的 `kubernetes-ca`/`etcd-ca`/`front-proxy-ca` sha256 指纹逐一对齐；etcd 3 成员 `endpoint health` 全 healthy；node 的 kubelet 凭据由控制面分发且 kubelet active、Node Ready | 真机 `make deploy` rc=0 + 二次执行不回退 [C18] |
| A21 | 服务启动有界性（v1.20 新增） | `etcd.service` 的 `TimeoutStartSec` 有限（非 0/infinity）；冷启动（空 `/var/lib/etcd`）下 `make deploy` 的 etcd:service 步骤有界（rc=0 或明确 fail），不得无限挂起；超时有可诊断信息 [C19] |
| A22 | 混合拓扑端到端（v1.21 新增） | 默认 `k8s_topology: hybrid` 下真机 `make deploy` rc=0：三 master 注册为 Node 且 `Ready`、containerd/kubelet/kube-proxy active、`crictl info` 正常；污点/角色标签 API 读回；CoreDNS/Cilium 在 master 上可调度或容忍污点；无 toleration 业务 Pod 0 副本落 master；二次执行四主机 `changed=0`；`control-plane-only` 变体仍 rc=0 且 master 非 Node [C17/A13/A19] |
| A23 | 基础工具依赖（v1.22 新增） | 目标主机安装/可用 `openssl`、`tar`、`unzip`（或变量覆盖的等价包）；base/prereq 任务幂等（二次 `changed=0`）；缺失时 fail fast 含工具名与修复提示；pki 证书生成与制品解压不因工具缺失中途失败 [C20] |
| A24 | SSH CA 免密登录与免密提权（v1.23 新增） | 节点 sshd 信任配置的 SSH User CA 公钥（`TrustedUserCAKeys` 指向受管文件，权限正确）；授权 principals/用户映射可配置；运维用户存在且 sudoers 规则幂等（NOPASSWD，范围可配置）；二次执行 `changed=0`；缺 CA 公钥/关键输入时 fail fast 可诊断；不落私钥到 git [C21] |
| A25 | SSH 用户证书签发/续签（v1.24 新增） | 提供受控签发/续签入口：输入 CA 私钥路径（外部）、用户公钥、principals、identity、有效期；默认有效期与格式可配置且文档化；生成证书权限正确并输出可判定信息；缺输入/CA 私钥不存在 fail fast；流程文档含续签/轮换约定；不将 CA 私钥写入仓库 [C22] |
| A26 | K8s 证书有效期与续签（v1.25 新增） | 文档明确 CA/leaf/SA 有效期与 `pki_renew_before_seconds`；提供检查证书到期的可执行命令/入口；提供续签流程（普通 converge 续签窗口内重签 + `pki_force_regen=true` 强制重签的使用边界）；续签后组件重载/重启约定可判定；不泄露私钥 [C23] |
| A27 | 加节点凭据自举（v1.26 新增） | 新节点无 CA/kubelet 凭据时，`playbooks/add-node.yml -l <new>` 单命令完成：从 PKI 权威机取得既有 CA、签发并分发本节点 kubelet cert/key；节点上不存在 `ca.key`；节点注册且 Ready 条件存在；权威机与既有节点 CA/产物哈希不变；第二次运行 `changed=0`；权威机缺 CA → rc≠0 且节点无新证书；`--check` 零写入；`preissued` 模式仍可用 [C24] |

## 7. 风险与开放问题（Risks & Open Questions）

**风险**
- **R1 环境与验证风险（高；v1.2 勘定，取代 v1.1 的「无 systemd」表述）**：2026-10-19 实测——
  **PID1 = systemd**（`systemctl is-system-running` → `running`）、**免密 sudo 可用**、docker daemon 由 systemd 托管且 `active`，
  但 **registry 不可达**（`docker pull` → `i/o timeout`，`docker images` 为空）；`molecule`/`testinfra`/`ansible-lint` 仍无法安装。后果：
  - ①**主机级效果**（内核模块真实加载、sysctl 生效、`swapoff`、主机名/时区、chrony 服务、firewalld/SELinux）：
    技术上具备 root 能力，但本机是**共享开发机，禁止执行破坏性主机变更** → 仍视为「未验证」，只做接线/`--check` 干跑断言；
  - ② **HA VIP 漂移、多节点 etcd、加节点、升级**：无可用容器/VM（无镜像），无法验证。
  - 缓解（已生效）：把 role 的可测面做成**可重定向的落盘面**——以沙箱前缀真实执行渲染/落盘，断言内容、权限、**幂等复跑 `changed=0`**；系统级动作以**接线断言（`--list-tasks`）+ `--check` 干跑**覆盖；契约与评估报告**逐项声明受限**，并给出真机/VM 复验步骤。**不得**把上述替代验证表述为「已验证生效」。
  - **已勘明的额外能力（v1.3）**：
    - `ip netns` 可用 → **HA/VIP/LB 可做真实验证**（veth 造 L2、真实 keepalived VRRP 漂移、真实 haproxy 负载均衡与健康检查），仅「单机 ≠ 多主机故障域」需声明；
    - `haproxy` / `keepalived` 未装入系统，但可从 RPM 解包到 `/tmp` 直接运行（`LD_LIBRARY_PATH`），**不污染宿主**；
    - etcd / k8s 控制面可用真实进程 + 高位端口在沙箱内跑通（单机多实例）。
  - **成本约束（v1.3）**：全量 `make test` 已增至 **~30 分钟/次**（T001–T007 共 7 套件，含真实 etcd 集群与控制面）。
    评估要求「连跑两次」时成本约 1 小时 → 后续任务应：优先把新套件做成可单跑（`make test-<name>`），
    评估时对**改动相关套件**连跑两次、全量套件按需跑一次，并在报告中如实说明。
    （v1.4 实测更新：T008 后全量 **~39 分钟/次**，8 套件合计 **1096** 条断言。
    v1.6 实测更新：T012 后全量 **~55 分 47 秒/次（3347s）**，12 套件合计
    `27/39/59/100/225/186/269/291/208/229/135/31` = **1799** 条断言；
    其中 `test-e2e` 约 **5.4 分钟**、`test-cluster-addons` 约 **5.7 分钟**，均可单跑。
    评估应「改动的套件连跑两次 + 全量按需一次」，并在报告中说明取舍。
    v1.7 实测更新：T013 后全量 **~61 分 33 秒/次（3693s）**，13 套件合计
    `27/39/59/100/225/186/269/291/208/229/135/175/31` = **1974** 条断言；
    `test-taints` 约 **5.5 分钟**（首次预取约 16 分钟）。
    v1.8 实测更新：T014 后全量 **~71 分 24 秒/次（4284s）**，14 套件合计
    `27/39/59/100/225/186/269/291/208/229/135/175/231/31` = **2205** 条断言
    （`test-add-node` 约 **10.8 分钟**，含 SKIP=2）。
    v1.9 实测更新：T015 后全量 **~81 分 39 秒/次（4899s）**，15 套件合计
    `27/39/59/100/225/186/269/291/208/229/135/175/231/268/31` = **2473** 条断言
    （`test-upgrade` 约 **10.2 分钟**，含 SKIP=2）。
    v1.10 预期：T017 后 `tests/e2e` 契约由 31 条增至 **59** 条，全量 **16 套件 / 2501 断言**
    （**未实跑**；T017 只改 `tests/e2e/`，以 `make lint` + taints 175/0 + add-node 231/0/2 回归替代）。
    v1.11 预期：T018 后 `test-add-node` 231 → **276**，全量预期 **16 套件 / 2546 断言**
    （**未实跑**；T018 只改 `roles/add-node` 与其测试，以 lint + e2e 59/0 + node 291/0 回归替代）。
    v1.12 预期：T019 后 `test-upgrade` 268 → **305**，全量预期 **16 套件 / 2583 断言**
    （**未实跑**；T019 只改 upgrade 测试与其 role 条件/任务名，以 lint + control-plane 269/0 + node 291/0 替代）。）
  - **无镜像验收范式（v1.4，T009 起强制）**：registry 不可达 → **任何任务都不得以「起 Pod/拉镜像」作为唯一验收手段**。
    必须把验收下沉到「真实进程 + 真实内核对象」：
    - Service/ClusterIP 类 → 沙箱真实 apiserver + 手工 `Endpoints`/`EndpointSlice` 指向**本地 mock 服务**，
      在 netns 内验证 iptables/ipvs 规则与 `curl <ClusterIP>:<port>` 实际可达；
    - 数据面类（CNI） → netns/veth 造拓扑 + 直接检查路由/BPF/接口状态，并声明「未验证真实 Pod 网络」；
    - 任何无法下沉的部分，契约 §5 必须逐项声明并给真机复验步骤。
  - **角色隔离降级（v1.4，已发生一次）**：2026-11-03 T008 r1 评估因 `harness-evaluator` 子代理持续
    `Free usage limit reached`，经用户授权由主会话临时兼任评估者（已在 `handoff.md` 标注）。
    该降级**不改变**验收标准；恢复配额后应回到独立子代理流程，避免「自产自评」成为常态。
- **R2 发行版碎片化（中高）**：cgroup v1/v2、SELinux、firewalld vs nftables、systemd 版本差异会引发非幂等失败。缓解：一级支持两个家族，差异集中收敛到 base role。
- **R3 版本矩阵（中）**：二进制 URL/校验和随版本变化，且组件兼容矩阵随版本演进。缓解：制品清单集中可配置 + 校验和必填。
- **R4 网络/Kernel 对 Cilium 的要求（中）**：内核版本不足导致数据面能力降级。缓解：前置检查 + 文档声明最低内核。
- **R5 升级不可逆（中高）**：etcd 数据格式与证书兼容性。缓解：升级前备份与显式回滚步骤（见 Q1）。
- **R6 安全默认过于宽松（低中）**：为跑通而放松认证会埋隐患。缓解：A7 将安全默认列入验收。
- **R7 冒烟脚本假绿（中；v1.6 由 T012 r1 报告 D1–D3 提出）**：验收脚本自身的「查询为空 → 断言恒真」
  （如 API 不可达时 `全部节点 Ready（0/0）`）、可控失败降级为 `SKIP`（如 Job 创建被拒）、
  参数缺值死循环，会让最终验收 A16 在真实故障下仍报 `RESULT=PASS`。
  缓解：①spec C14 作为硬约束；②**T017** 在 T016 之前关闭 D1–D3，并补齐参数解析的负例测试
  （缺值 → `rc=2`）；③T016 的验收必须在「人为断开/错误 kubeconfig」下反证脚本会 `FAIL`。
- **R8 真实多主机 PKI 未验证（高；v1.18 由 T023 真机复跑暴露）**：既有测试均为单主机沙箱，`pki` role 在每台
  master 本地生成 CA；真实部署三 master 的 `kubernetes-ca`/`etcd-ca`/`front-proxy-ca` 指纹互不相同 →
  etcd peer `tls: bad certificate`、API 不可用，`make deploy` 无法 rc=0。缓解：**T024** 收口单一来源 CA +
  node 凭据分发，并以真机 `make deploy` rc=0 + etcd 健康作为验收；此后多主机场景纳入回归。

**开放问题（本 spec 不阻塞，由默认决策兜底）**
- **Q1** etcd 备份/恢复与灾难恢复是否属本阶段范围？（默认：**不在** roadmap 主线，仅在升级任务中要求「升级前备份」）
- **Q2** 是否需要完整 air-gap 离线包（打包所有二进制+镜像），而非仅代理？（默认：**仅代理 + 可选本地制品目录**）
- **Q3** 升级是否需支持跨多个 minor 连续升级与自动回滚？（默认：**仅相邻 minor 升级 + 手工回滚**）

## 8. 默认决策（含假设）— Planner 冻结，供下游一致引用

**D1 · HA 机制**
- 决策：默认 **keepalived（VRRP VIP）+ haproxy（apiserver 负载均衡）**；通过变量可切换为 **kube-vip**。
- 假设：环境允许使用 VRRP（同二层网段、允许 112 端口协议）。若为云环境不支持 VRRP，则使用 kube-vip 的 ARP/BGP 模式。**该差异必须可配置而非硬编码。**

**D2 · kube-proxy 与 Cilium 模式**
- 决策：默认**保留 kube-proxy**，Cilium 以 VXLAN 隧道模式运行；`kubeProxyReplacement` 作为**可选项**暴露。
- 假设：兼容性优先于性能，默认路径必须能在最广泛内核上跑通。

**D3 · 版本基线与制品来源**
- 决策：目标基线 **k8s ≥ 1.24**（默认示例取一个当前稳定 minor）；组件二进制统一从官方发布地址获取并**强制 sha256 校验**；etcd 使用官方二进制独立部署（非容器）。
- 假设：生产环境可访问官方源或已配置代理/本地制品目录；不支持无校验下载。

> 其余可配置面（CIDR、端口、路径、镜像仓库、CNI 参数）一律变量化并给默认值（见 `repo-conventions.md` §3）。

**D5 · 许可证**
- 决策：开源 **MIT License**；文件 `LICENSE`（标准 MIT 文本，版权 `laazua`（2026）。
- 假设：后续新增第三方依赖/代码须为 MIT/Apache-2.0 兼容许可，不引入 AGPL/GPLv3-only 等重许可。
- 理由：满足用户本次补充需求，且对内部/小团队部署工具的再分发友好。

**D6 · 拓扑与组件归属（v1.21 改写，用户决策 C；取代 v1.19 决策 B）**
- 决策：默认 **混合拓扑**（`k8s_topology: hybrid`）——master 兼作 Node，`control-plane` play 显式装配
  `containerd`/`kubelet`/`kube-proxy`，写 `node-role.kubernetes.io/control-plane` 标签 + `NoSchedule` 污点；
  `control-plane-only` 保留为可选模式（master 非 Node，不装运行时，不写污点）。
- 假设：master 成为 Node 后需消耗 CRI/CNI 资源，调度隔离完全依赖 `NoSchedule` 污点 + CNI/DNS 容忍；
  控制面节点不承载业务（无 toleration 的 Pod 不得落 master）。
- 理由：用户明确要求改为混合拓扑并显式装配 kubelet + 打污点；同时保留 control-plane-only 以不丢失既有
  已验证路径与回退能力（v1.19 行为仍在测试中覆盖）。

**D7 · PKI 单一来源（v1.18）**
- 决策：CA 由单一来源生成并分发到全部 master（同一指纹）；node kubelet 凭据由控制面签发并分发。
- 假设：分发走 Ansible（delegate_to/fetch+copy）或共享制品目录，不引入外部 secret 管理。
- 理由：真实部署三 master CA 指纹各不相同，etcd peer TLS 互拒、API 不可用；A5/A6/A8 均依赖集群级 PKI 一致。

**D8 · 服务启动有界性（v1.20）**
- 决策：`Type=notify` 服务不得配 `TimeoutStartSec=0`（无限）；etcd 启动必须设置有限超时，超时 fail fast 并输出诊断
  （含本成员状态、peer 可达性、最近日志定位命令），禁止 playbook 无限挂起。
- 假设：冷启动首成员可能因 peer 未就绪而暂时无法 READY，有限超时后由编排层决定是否重试/ rollback，而不是干等。
- 理由：用户清理后手动重装，`systemctl start etcd.service` 因 `Type=notify` + 无限超时 + 无 quorum 永久停在 activating，
  实测卡死 >10 分钟（真机证据：journal 持续 pre-vote、2380 connection refused、无 `ready to serve`）。

**D9 · 污点与调度隔离（v1.21）**
- 决策：混合拓扑下三 master 统一写 `node-role.kubernetes.io/control-plane` 标签与 `:NoSchedule` 污点（幂等，
  API 读回校验）；不引入 `NoExecute`（避免驱逐既有系统 Pod）。CNI/CoreDNS 的容忍由 addon 清单保证。
- 假设：业务清单若显式带 toleration 可落 master（用户自担）；默认路径不提供。
- 理由：master 有 kubelet 后必须防止业务抢占控制面资源；taints 入口已存在，扩展其默认作用对象即可。

**D10 · 基础工具依赖（v1.22）**
- 决策：`openssl`/`tar`/`unzip` 由 base/prereq 统一安装并校验，包名按 `ansible_os_family` 映射且可变量覆盖；pki/download 只做能力探测+fail fast，不重复实现安装逻辑。
- 假设：目标主机可通过配置的包管理器安装这些基础包（离线/受限环境由用户提前准备或配置本地 repo）；工具版本不强绑，满足 `openssl version`、`tar --version`、`unzip -v` 可执行即可。
- 理由：实测类环境常缺少 unzip 或 openssl 导致 pki/解压中途失败且报错晦涩；前置统一处理可把失败前移、信息可诊断、行为幂等。

**D11 · SSH CA 免密访问（v1.23）**
- 决策：新增独立 role（如 `ssh-ca`）管理 SSH User CA 信任与免密提权用户；默认仅消费**CA 公钥**（外部提供路径/内容变量），不在仓库内生成或存储 CA 私钥。支持 principals/证书授权原则的最小可配置集合；sudoers 使用 `/etc/sudoers.d/` 片段，幂等且可校验（visudo -cf 或等价）。
- 假设：CA 私钥由运维侧离线保管并签发用户证书；集群节点允许重载 sshd；免密提权默认授予指定运维用户（默认可与 `ansible_user` 对齐），NOPASSWD 范围默认 `ALL` 但变量可收窄。
- 理由：满足“通过 SSH CA 免密登录 + 免密提权用户”运维需求；将信任根（CA 私钥）留在仓库外，降低泄露风险；role 独立可单独审计与开关。

**D12 · SSH 用户证书签发/续签（v1.24）**
- 决策：提供仓库内受控流程（文档 + 可执行入口，如 `scripts/` 辅助脚本或 Makefile 目标；实现形式由 Generator 选），调用 `ssh-keygen -s` 签发用户证书；CA 私钥通过外部路径参数传入，禁止入库/复制到 repo。默认有效期 **`+8h`**（可变量覆盖），默认 principals 可配置，identity 必填或可默认带时间戳。
- 假设：签发机已安装 openssh/ssh-keygen；运维在证书到期前重新签发（续签=重新签发并替换用户端证书）；节点侧 TrustedUserCAKeys 不变。短有效期降低泄露窗口，需配合续签习惯。
- 理由：补齐 T031 遗留的“过期时长/续签机制”问题；把流程标准化、可审计，但不把 CA 私钥纳入仓库管理。

**D13 · K8s 集群证书续签（v1.25）**
- 决策：复用既有 pki role 的幂等/自愈语义作为续签引擎：证书进入 `pki_renew_before_seconds` 窗口、过期、损坏、或 `pki_force_regen=true` 时重签；CA 私钥仅在缺失/不匹配时重建。提供显式检查/续签入口（脚本或 playbook/Makefile 目标）与文档；续签后给出控制面/etcd/kubelet 等组件 reload/restart 约定。
- 现状事实：`pki_ca_duration_days=3650`、`pki_cert_duration_days=3650`、`pki_renew_before_seconds=2592000`（30天）；SA keypair 无有效期；SAN 变化不自动重签需 `pki_force_regen=true`。
- 假设：续签在可维护窗口执行；强制重签可能导致组件短暂不可用，需文档警告。自动无中断轮换不在本次范围。
- 理由：用户询问证书过期与续签支持；项目已有重签能力但缺运维入口与明确承诺，需收口为可判定验收。

**D14 · 加节点凭据来源（v1.26）**
- 决策：`add_node_cert_mode=sign`（默认）重新定义为「由既有集群的 PKI 权威机用其 CA 签发本节点 kubelet 证书后分发」；
  worker 不再需要、也不得持有 CA 私钥。权威机默认取 `groups['k8s_master'][0]`，可用变量覆盖为实际持 CA 私钥的 master。
  `preissued` 保留为人工预分发模式（air-gapped/审批流）。
- 假设：`[k8s_master]` 至少有一台可 SSH 且持有既有 CA 证书与私钥；worker 与权威机网络可达；CA 私钥已在权威机（T024 单一来源）。
  不引入把 CA 私钥复制到 worker 的路径。
- 理由：README 承诺「只对新节点执行」一条命令加节点；实测新节点无 CA 时 validate 直接失败，要求人工预拷贝，违背该承诺。
  把签发放到权威机同时移除 worker 上的 CA 私钥暴露面。

**D4 · 执行身份（v1.14）**
- 决策：默认 **普通用户 SSH + 免密 sudo**（`ansible_user=<user>`，play 级 `become: true` → root）。
  不使用 root 直连；不引入 `become_user` 细分（全部需 root 落盘/启停）。
- 假设：目标主机已为运维用户配置 `NOPASSWD` sudo，且控制端（`delegate_to: localhost` 的 verify 任务）
  同样具备 sudo。若环境无免密 sudo，用户须提供 `ansible_become_password` 或 `-K`。
- 理由：最小权限；与 `repo-conventions.md` §6 一致；避免把 root 凭据散落到 inventory。

## 9. 需求 → 落点对照（覆盖自检）

| README 要求 | 覆盖 |
| --- | --- |
| 二进制部署脚本 | G1 / §4 / A12 |
| Ansible + role 结构 | G4 / §4 / A1 |
| CRI = containerd | G5 / A8（默认决策 D2 附注） |
| CNI = Cilium | G6 / A10 / D2 |
| master 高可用 | G7 / A5,A6,A7 / D1 |
| 业务只落 node（master 非 Node，v1.18） | G8 / A13 / D6 |
| 可加节点 | G9 / A14 |
| 可升级 | G10 / A15 / D3 |
| TDD | G12 / C7 / 全部任务 QAgate |
| 下载代理 | G11 / A3 / C6 |
| 任意版本 | G2 / C1 / D3 |
| 任意发行版 | G3 / C2 / R2 |
| harness 系统 | G13（已满足，非本 roadmap 范围） |
| 执行身份：普通用户 + 免密 sudo（用户补充，v1.14） | C15 / A17 / D4 / T020 |
| 开源协议 MIT（用户补充，v1.15） | D5 / A18 / T021 |
| 拓扑与组件归属（默认混合拓扑，用户决策 C，v1.21） | C4 / C17 / A13 / A19 / D6 / D9 / T027 / T028 |
| 混合拓扑端到端验收（v1.21） | A22 / T029 |
| 控制面组件归属（control-plane-only 可选模式，用户决策 B，v1.19） | C17 / A19 / D6 / T023 / T025 |
| PKI 集群一致性（真实多主机，v1.18） | C18 / A20 / D7 / T024 |
| 服务启动有界性（清理后冷启动，v1.20） | C19 / A21 / D8 / T026 |
| 基础工具依赖（openssl/tar/unzip，v1.22） | C20 / A23 / D10 / T030 |
| SSH CA 免密登录与免密提权用户（v1.23） | C21 / A24 / D11 / T031 |
| SSH 用户证书签发/续签受控流程（v1.24） | C22 / A25 / D12 / T032 |
| K8s 集群证书有效期与续签（v1.25） | C23 / A26 / D13 / T033 |
| 加节点凭据自举（新节点无 CA 一条命令，v1.26） | C24 / A27 / D14 / T034 |
| 生产可用（功能面：CNI/DNS/API，v1.31） | G22 / C25 / A28 / D15 / T049 / T048 |
| 部署完整性门禁（组件/配置/工具不缺，v1.31） | G23 / C26 / C27 / A29 / A30 / D17 / T050 |
| 数据面连通性覆盖（host/Pod/VIP，v1.31） | G24 / C28 / A31 / R9 / T049 |
| 干净状态可复现重装（v1.31） | G25 / C29 / A32 / T051 |

## 10. v1.30 生产可用 / 一条命令完整部署（基于 2026-12-07 真机验收）

### 10.1 背景（真实证据）
- 真机 4 节点（3 master + 1 node）干净后 `make deploy` 多次中断；修复 T041/T042 + 手工补救后达到：4/4 Ready、控制面 active、Cilium Pod 4/4+2/2 Running、CoreDNS Pod Running 但 0/1 Ready。
- **未达标**：Cilium 未接管 CNI（`CNI Config file: CNI configuration management disabled`，`/etc/cni/net.d/10-bridge.conflist` 仍在）；CoreDNS `no route to host` 访问 `10.0.0.100:6443`；非一条命令。

### 10.2 必须关闭的缺口（验收门）
- G14: `make deploy INVENTORY=inventory/hosts.ini` 在干净节点上 **RC=0** 完成（含 control-plane + node + taints），无需手工拷贝二进制/手工 apply/手工改路由。
- G15: 控制面/节点均安装受管 `kubectl`（版本与集群一致）到固定路径；playbook/taints/cluster-addons 统一使用该路径。
- G16: CNI **只有 Cilium** 生效：cilium conflist 存在、无 active `10-bridge.conflist`；Cilium CNI management enabled；`cilium status` 健康、Cluster health N/N。
- G17: CoreDNS Ready（N/N）、`kube-dns` endpoints 非空；Pod 内 `nslookup kubernetes.default.svc.cluster.local` 返回 `10.96.0.1`；Pod→`10.0.0.100:6443` 可达。
- G18: 所有 master+node 对 `k8s_vip` 可达（host 路由）；不依赖手工 `ip route`。
- G19: containerd 镜像代理（HTTP/HTTPS/NO_PROXY）可配置且默认可填；`NO_PROXY` 覆盖 localhost/127.0.0.1/集群 CIDR/Service CIDR/Pod CIDR/VIP/节点网段。
- G20: SELinux 场景可配置（支持 policy 参数或明确受支持模式），不因绑定 16443 失败；默认行为文档化。
- G21: `node.yml` 不再写入与 Cilium 冲突的 bridge CNI（当 CNI=cilium）；clusterDNS 指向 kube-dns 且不被跳过。

### 10.3 约束
- 不改端口口径：`k8s_vip=10.0.0.100`、`k8s_apiserver_port=6443`、`haproxy_port=16443`、`kubernetes 10.96.0.1:443→6443`。
- 仍是二进制部署 + containerd + Cilium + keepalived/haproxy；不引入 kubeadm。
- 破坏性 reset 仅在用户确认范围内执行；不得误伤 `/etc/ssh`、sudoers、CA 私钥。
- 每个缺口独立任务、TDD、可回滚；不把手工临时补救当作“完成”。

## 11. v1.31 生产可用收口 · 数据面连通 + 完整性门禁（2026-12-08）

### 11.1 背景（真机证据，按发生顺序）

| # | 现象 | 根因（已核实） |
| --- | --- | --- |
| 4th deploy | `control-plane.yml` 写 `10-bridge.conflist` 失败（ENOENT / SELinux context） | node.yml 已去 bridge，master 侧漏改 |
| 5th deploy | `verify.yml` 拦下：4 台无 `/opt/cni/bin/cilium-cni` | ConfigMap 用 Helm 点号键（`cni.install` 等），agent 视为未知 flag **静默忽略** |
| 6th deploy | 仍无二进制 | `install-cni` 只写 CNI 配置，**不安装二进制**；官方 chart 用 `install-cni-binaries` initContainer 拷贝 |
| 7th deploy | 二进制/conflist 就位、无 bridge，CoreDNS `0/1` 超时 | 配置写入后 **DaemonSet 未重启**，新 flag 只在进程启动时读取 |
| 7th 后实测 | CoreDNS `dial tcp 10.0.0.100:6443: i/o timeout`；`host→Pod` 100% 丢包、`Pod→节点 host` 失败、`Pod→cilium_host` 失败、`Pod→VIP` 超时、跨节点 Pod↔Pod 失败 | **数据面整体不通**；`cilium status` 报 Cilium OK、endpoint ready、路由存在、TCX 已 attach、无持续 drop 事件 → 根因未定（目标内核 6.12 / Cilium 1.16.3 的兼容性为重点怀疑） |

**结论**：本项目已不止一次出现"清单看着齐全，但组件缺一块 / 配置被静默忽略 / 配了不生效"。
因此"组件 Running"不能再作为可用性证据；必须把**功能面连通**与**部署完整性**写成硬门禁。

### 11.2 目标（v1.31 新增）

| # | 目标 | 落点 |
| --- | --- | --- |
| G22 | **生产可用 = 功能面可用**：部署完成后无需手工补救即可承载业务 Pod（CNI 数据面、DNS、API 访问均真实可用） | T049 / T048（A28） |
| G23 | **部署完整性**：受管清单与宿主产物"该有的一样不少"；未知/无效配置必须 fail fast，不得静默忽略 | T050（A29/A30） |
| G24 | **数据面连通性覆盖**：host↔Pod、Pod↔Pod（同/跨节点）、Pod→Service/VIP 全部有可判定验证 | T049（A31） |
| G25 | **干净状态可复现**：提供带确认与范围约束的重装入口，清理后一条命令可再次得到可用集群 | T051（A32） |

### 11.3 约束（v1.31 新增）

25. **生产可用判定（C25，T048 起适用）**：`make deploy` 成功只代表"编排完成"，**不代表可用**。宣称生产可用必须同时满足：
    ①CNI 数据面功能面通过（见 C28/A28）；②CoreDNS Ready 且集群内 DNS 解析正确；③Pod 可访问 `k8s_vip:k8s_apiserver_port`；
    ④无 `CrashLoopBackOff` 的系统组件；⑤二次执行 `changed=0`；⑥过程中**零手工补救**。
    任一不满足即判未完成，不得以"组件 Running / 文件存在"替代。
26. **部署完整性门禁（C26，T050 起适用）**：受管组件必须有**可枚举的完整性清单**（对象：SA/RBAC/CRD/ConfigMap/DS/Deployment；宿主产物：
    CNI 二进制、conflist、kubectl、容器运行时/节点二进制），并由测试逐项断言；删除任意一项必须判红（牙齿）。
    部署后验证必须**指名缺失项**并给出修复方向，禁止"超时了但不知道缺什么"。
27. **配置生效性（C27，T050 起适用）**：一次配置变更必须给出四段证据链——**渲染 → apply → 生效（必要时重启）→ Ready**；
    仅有"渲染文件里有"或"ConfigMap 写入了"不算生效。任何被上游组件当作未知项忽略的键，必须在校验阶段判红。
28. **内核/组件兼容基线（C28，T049 起适用）**：Cilium 版本必须落在其官方支持的**内核与发行版矩阵**内；目标节点内核不在矩阵内时，
    优先升级 Cilium 版本（变量化、sha 校验、文档化）或选择受支持内核，并以配置/文档表达。
    不得把"手工改内核参数、关闭数据面特性"作为默认修复路径；探测到不兼容基线应 fail fast 且信息可诊断。
29. **干净状态重装（C29，T051 起适用）**：破坏性清理必须是显式入口，且：①需显式确认变量/参数，缺省拒绝执行；
    ②范围可选（全部/分组/单机）；③**永不**触碰 `/etc/ssh`、`/etc/sudoers*`、SSH CA 信任与 CA 私钥；
    ④`--check` 零写入；⑤二次执行 `changed=0`；⑥清理后同一 inventory 一条命令可重新部署成功。

### 11.4 验收（v1.31 新增）

| A# | 验收项 | 判定方式（概要） |
| --- | --- | --- |
| A28 | 生产可用（功能面） | 4 节点真机：`host→本机 Pod` 与 `Pod→本节点 host` 双向可达；同节点与跨节点 Pod↔Pod TCP 可达；CoreDNS `Ready=N/N`；Pod 内 `nslookup kubernetes.default.svc.cluster.local` = `10.96.0.1`；Pod→`https://k8s_vip:k8s_apiserver_port` 得到 TLS/HTTP 响应（非超时）；`kubectl get pods -A` 无 `CrashLoopBackOff`；**零手工补救** [C25/G22] |
| A29 | 部署完整性门禁 | 完整性清单测试逐项通过；人为删除任一组件/产物的牙齿测试判红；`verify` 失败信息含具体缺失项与修复提示 [C26/G23] |
| A30 | 配置生效性 | 渲染出**真实 flag / 合法键**（无点号键、无未知键）；apply 后滚动重启并等待 Ready；改动 ConfigMap 后重跑，agent 进程已重启且行为随之改变；反例（点号键/未知键/不重启）判红 [C27/D17] |
| A31 | 数据面兼容性 | 目标内核/发行版与 Cilium 版本落在支持矩阵内（或明确记录例外与理由）；探测到不兼容基线时 fail fast 且有可诊断信息；数据面检查覆盖 host/Pod/VIP 三类 [C28/G24] |
| A32 | 干净状态重装 | 缺少确认参数 → 拒绝且零变更；指定范围清理只影响该范围；`/etc/ssh`、sudoers、SSH CA 信任与私钥保留；`--check` 零写入；清理后 `make deploy` 一次成功；二次清理 `changed=0` [C29/G25] |

### 11.5 风险（v1.31 新增）

- **R9 目标内核上的 Cilium 数据面（高）**：实测 kernel 6.12 + Cilium 1.16.3 出现"控制面全绿、数据面全断"；
  典型候选为 TCX attach / host routing / rp_filter 与新版内核的行为差异。若不能在配置层解决，需评估升级 Cilium 或调整节点内核基线。
  缓解：T049 以真机最小复现 + 二分变量（`attach mode`/`routing mode`/`rp_filter`/版本）定位；修复必须走变量化配置并纳入 A31。
- **R10 手写清单与上游 chart 漂移（高）**：已连续暴露三处"缺一块"（点号键、缺 initContainer、配置不重启）。
  缓解：T050 把完整性清单与键名校验固化为测试；新增/升级 Cilium 时以官方 chart 为对照评审。

### 11.6 决策（v1.31 新增）

**D15 · 生产可用判定口径**
- 决策：以 **C25 + A28** 的功能面证据为准；组件 `Running`、文件存在、`rollout status` 成功都不单独构成可用证据。
- 假设：验收环境可提供一个已缓存的最小镜像（如 `busybox`）用于 Pod 内探测；无法提供时该项显式 `SKIP`（不计 PASS，C14）。
- 理由：多轮真机出现"组件都在、网络不通"，口径不收紧会持续误判完成。

**D16 · Cilium 版本与内核基线**
- 决策：以 Cilium 官方支持矩阵为准选择版本；默认值必须落在目标发行版内核的受支持范围内，版本仍变量化并可覆盖。
- 假设：允许升级 Cilium minor（保持端口/VIP/CNI 口径不变）；不因此引入 kube-proxy replacement 或改变拓扑。
- 理由：v1.31 的真实故障优先级高于"保持旧版本"；兼容性应由矩阵保证，而不是靠部署后逐个打补丁。

**D17 · 配置键以 agent 真实 flag 为准**
- 决策：Cilium ConfigMap/启动参数中的键必须是 agent 实际接受的 flag 名（连字符）；未知键、点号键在渲染校验阶段判红。
  配置变更后必须重启工作负载并等待 Ready 才算生效。
- 假设：可通过镜像内 `cilium-agent --help` 或受控的键白名单校验；不引入额外外部依赖。
- 理由：点号键被静默忽略导致三轮真机排查，属于"沉默失败"，必须在测试层消灭。

### 11.7 任务落点（v1.31）

- **T046（修订）**：只负责"CNI 由 Cilium 接管"（键名/二进制/生效性/去 bridge/verify 存在性检查）；把 CoreDNS Ready、DNS、Pod→VIP 移出。
- **T049**：数据面连通性根因修复（host↔Pod / Pod↔Pod / Pod→VIP），以 A28/A31 验收。
- **T050**：完整性清单 + 配置键校验 + `verify` 失败可诊断（A29/A30）。
- **T051**：干净状态重装入口（A32）。
- **T048**：最终一条命令真机验收，按 C25/A28 判定，证据落报告。

## 12. 规格增量（v1.32，2026-12-08）— 新增 worker 节点接入现有集群

> 背景：T048 已在 4 节点（3 master + 1 node）上验证干净部署/幂等/功能面通过。用户新增需求：在**不重建现有集群**的前提下，为当前集群加入一个新的 worker 节点。

### 12.1 新增目标（G）

- **G26 · 新增节点可加入现有集群**：在集群已运行（控制面/既有 worker 正常）的前提下，向 inventory 新增一台 worker，
  仅对该节点执行一次 add-node，即可将其纳入集群并承载业务 Pod；不重建 CA、不重装/不影响既有节点。

### 12.2 新增约束/不变量（C）

- **C30 · 加节点不破坏既有集群**：add-node 只作用于 `-l <new-node>` 指定目标；不得重建/轮换 CA（复用 C24）；
  不得重启/变更既有 master/既有 worker 的服务与证书；既有节点 `Ready` 状态与 Pod 运行不受影响。
- **C31 · 新节点与现网口径一致**：新节点走与现有 node 相同入口（`playbooks/add-node.yml`），复用已验证的数据面/代理/SSH/证书自举口径
  （C4/C24/C25/C28）；`kubelet_apiserver_url=https://k8s_vip:k8s_apiserver_port`（6443），不切 haproxy 端口。

### 12.3 新增验收（A）

- **A33 · 新 worker 加入现有集群**：在 inventory `[k8s_node]` 新增目标主机并具备 SSH/sudo 前提后，
  `ansible-playbook -i inventory/hosts.ini playbooks/add-node.yml -l <new-node>` **RC=0**；
  `kubectl get node <new-node>` 为 `Ready`（非 control-plane 角色）；Cilium agent 在该节点 Ready；CoreDNS 可用；
  该节点可调度 Pod 且 Pod 可访问 `kubernetes.default.svc.cluster.local` / `https://k8s_vip:k8s_apiserver_port`；
  二次执行 `changed=0`；既有 4 节点仍 Ready、既有 Pod 无异常重启（验收前后对比）。
  若无真实新主机，必须显式声明“受限未验”，不得宣称 PASS（C13/C14）。

### 12.4 决策/假设

- **D18 · 新节点前置与命名**：新节点按既有约定提供（可达 IP、主机名、SSH 免密+sudo、时间同步、与集群网络互通）；
  先完成 SSH 信任（按 T039/T040 口径）再执行 add-node。默认不改现有 inventory 的既有条目，只新增节点条目。
- **风险 R11（中）**：当前环境仅 4 台真实主机均已入集群；若无第 5 台空闲主机，A33 真机实证受限，只能做静态/沙箱回归+操作手册收口。

### 12.5 任务落点（v1.32）

- **T052**：新增 worker 节点接入现有集群（add-node 真机/沙箱验收 + 文档/证据）。

## 13. 规格增量（v1.33，2026-12-08）— Makefile 运维入口收拢

> 背景：功能已具备（SSH CA 引导/续签、deploy、add-node、K8s 证书续签），但入口分散在多个 ansible-playbook 命令与脚本；
> 用户要求把 4 类常用功能收拢到 Makefile，并在操作中提醒易混淆的外部主机前置。

### 13.1 目标（G）

- **G27 · Makefile 统一入口**：SSH CA 引导/用户证书续签、集群部署、新节点加入、K8s 证书检查/续签均可通过 `make <target>` 发现与执行（Makefile 为薄封装，不复制 playbook 逻辑）。

### 13.2 约束（C）

- **C32 · 薄封装不改语义**：Makefile 仅拼装已存在的 playbook/脚本命令与必要变量；不得改变 playbook/role 行为、默认值或安全约束（C21/C22/C24/C29/C30 仍成立）。
- **C33 · 危险/易混淆操作必须提醒**：涉及破坏性/前置/易混淆对象的目标在执行前 `echo` 明确提醒；提醒文本必须与 docs 一致。

### 13.3 验收（A）

- **A34 · 入口完整且可发现**：`make help` 可见至少：`ssh-ca`（SSH CA 信任+sudo 前置）、`ssh-cert-renew`（用户证书续签，封装 `scripts/ssh_user_cert.sh`）、`deploy`（已有）、`add-node`（注册新 worker）、`pki-check`（已有）、`pki-renew`（K8s 证书续签，`site.yml --tags pki`）；各目标支持 `INVENTORY=...`（适用时）。
- **A35 · add-node 提醒消歧**：`make add-node` 在未提供 `NODE=<name>` 时失败并打印用法；执行前/帮助中明确提醒：
  - `ip route replace <k8s_vip>/32 dev <k8s_vip_interface>` 与 `admin.conf` 拷贝是 **“长期外部主机使用 kubectl 访问集群（VIP）”** 的手工前置（仓库不自动处理外部主机）；
  - **不是**注册新 worker 节点前提；`add-node.yml` 会自动处理节点侧 admin.conf 分发与 VIP 路由救急（仅本节点）。
  - 新节点前置应是：加入 `[k8s_node]`、SSH CA/免密 sudo 可用、网络互通；示例命令给出 `-l <new-node>`。
- **A36 · 安全提醒**：`ssh-ca` 目标提醒“部署前置、CA 私钥不入库/不上节点”；`ssh-cert-renew` 提醒私钥路径与有效期；`pki-renew` 提醒续签后滚动重启组件、SAN 变化需 `PKI_FORCE_REGEN=true` 维护窗口。`reset` 已有确认门禁（保持）。

### 13.4 决策

- **D19 · Makefile 只做薄封装**：变量通过 `make VAR=...` 传入；不在 Makefile 内写业务逻辑。默认 `INVENTORY` 仍为 `inventory/hosts.example`（不改变）；真实执行时用户显式传 `INVENTORY=inventory/hosts.ini`。

### 13.5 任务落点

- **T053**：Makefile 收拢 4 类运维入口 + 消歧提醒（docs/tests 同步）。

## 14. 规格增量（v1.34，2026-12-08）— ssh-ca 首次引导密码透传

> 背景：`make ssh-ca` 当前固定执行 `ansible-playbook -i $(INVENTORY) playbooks/ssh-ca.yml`，无 `LIMIT/EXTRA` 透传；
> 首次引导（目标机尚未配好 zhangsan 免密/sudo）需要 root 密码/ask-pass，用户被迫绕过 Makefile。

### 14.1 目标/约束
- **G28**：`make ssh-ca` 支持首次引导场景（限定节点 + 交互式密码询问或受控 extra-vars 透传），无需绕过 Makefile。
- **C34**：Makefile 不接收/不记录明文密码值；密码仅通过 Ansible 交互参数（`--ask-pass`/`-K`）或用户自行在命令外提供的方式传入；不得写入仓库/日志目标。
- **C32 仍适用**：薄封装。

### 14.2 验收
- **A37**：`make ssh-ca` 支持 `LIMIT=<host-or-group>`（映射 `-l`）与 `EXTRA='...'`（透传 ansible-playbook 参数）；示例：`make ssh-ca INVENTORY=inventory/hosts.ini LIMIT=k8s-node-02 EXTRA='-e ansible_user=root --ask-pass'`。
- **A38**：`make help`/目标提醒说明首次引导用法与“密码不入库、不写入 Makefile 变量值”。
- **A39**：静态测试/牙齿覆盖 LIMIT/EXTRA 透传与提醒。

### 14.3 任务落点
- **T054**：ssh-ca Makefile 首次引导透传（LIMIT/EXTRA + 提醒 + 测试）。

## 15. 规格增量（v1.35，2026-12-08）— ssh-ca 首次引导一键参数

> 背景：用户反馈首次引导仍需手写 `EXTRA='-e ansible_user=root --ask-pass'`，希望 `make ssh-ca` 更直接。

### 15.1 目标/约束
- **G29**：`make ssh-ca` 提供显式首次引导开关（如 `BOOTSTRAP=root`），自动附加 root 用户与交互式密码询问，无需手写 EXTRA。
- **C34 仍适用**：不接收/不记录明文密码值；仅触发 `--ask-pass` 交互。

### 15.2 验收
- **A40**：`make ssh-ca INVENTORY=... BOOTSTRAP=root` 等价于首次引导（含 `-e ansible_user=root --ask-pass`，可与 `LIMIT=` 组合）；默认不启用 BOOTSTRAP 时行为不变。
- **A41**：help/提醒给出该用法；不存密码。

### 15.3 任务落点
- **T056**：make ssh-ca BOOTSTRAP 一键首次引导。

## 16. 规格增量（v1.36，2026-12-08）— README/USAGE 文档收拢

> 背景：README 信息偏多；用户希望 README 只保留项目简介与 Makefile 用法，其余细节放到 USAGE.md。

### 16.1 目标/约束
- **G30**：README 简洁可扫读：项目一句话说明 + Makefile 常用入口（含 ssh-ca BOOTSTRAP 首次引导示例）+ 指向 `docs/usage.md` 的链接。
- **C35**：不丢失已有关键运维信息；细节迁移/保留到 `docs/usage.md`。不改代码/行为。
- **C33 仍适用**：add-node 外部主机 kubectl 前置消歧提醒在文档中保持清晰。

### 16.2 验收
- **A42**：README 包含项目简介、前置/快速开始、Makefile 常用命令表或示例（至少 ssh-ca/deploy/add-node/pki-check/pki-renew/reset），含 `make ssh-ca INVENTORY=inventory/hosts.ini BOOTSTRAP=root`（及单台 LIMIT 示例）。
- **A43**：README 中非必要细节（架构长说明/完整运维步骤）移至/引用 `docs/usage.md`；USAGE 保留完整细节与消歧说明。
- **A44**：文档链接有效、lint/syntax 不受影响（docs-only）。


### 16.3 任务落点
- **T057**：README 精简 + Makefile 用法收拢 + 细节归位 USAGE.md。

## 17. 规格增量（v1.37，2026-12-08）— 生产硬化优化（基于代码级审计）

> 来源：代码级对照官网二进制/HA 安装要求审计（只读）。结论：**有条件生产（受控内网）**；
> 主链路已具备，但存在安全/可观测/凭据最小权限/生命周期闭环缺口。

### 17.1 目标
- **G31**：补齐 P0 安全基线：apiserver secrets at-rest 加密、审计日志/策略。
- **G32**：补齐 P1 凭据最小权限与显式校验：kube-proxy/CoreDNS 不再使用 admin.conf；apiserver 显式配置 `--kubelet-certificate-authority`。
- **G33**：补齐 P1 生命周期/准入：证书“检查->续签->分发->重启受影响组件”闭环可一键执行；PodSecurity/Admission 基线可配置（安全默认）。
- **G34**：补齐 P2 运维基线：日志轮转/资源护栏（可配置、默认保守）、升级 drain/cordon（可选）、独立 etcd 备份/恢复入口、真实环境验收清单。

### 17.2 约束 / 默认决策
- **C36**：所有硬化项保持“可配置、幂等、可回滚/可关闭”（兼容已有集群）；默认值偏安全但不得破坏现有已验收主路径（VIP 6443/haproxy 16443/10.96.0.1:443→6443 不变）。
- **C37**：密钥/加密密钥/审计日志中的敏感信息不入库；加密 provider 配置与密钥在权威节点本地生成（0600），不提交仓库。
- **C38**：不改 CNI 数据面已收敛口径（T046/T049/T048 证据链）与 add-node 外部主机消歧（C33）。
- **C39**：kubelet 仍默认预签发证书模式（C24）；本轮只做“生命周期闭环自动化”，TLS bootstrap/自动轮转作为后续可选（不在本轮默认切换）。
- **D20（加密默认）**：apiserver 启用 `--encryption-provider-config`（默认开启），provider 配置由 role 在控制面权威机渲染；首个 provider 使用 `aescbc`（密钥本地生成/可注入），末尾保留 `identity` 以兼容读取旧明文；轮换按“新增 key->重启 apiserver->重写 secrets”流程文档化。
- **D21（审计默认）**：默认开启审计策略（最小可用 policy 模板）+ 日志路径/轮转参数（maxage/maxsize/maxbackup 可配）；日志目录权限受限。
- **D22（凭据）**：kube-proxy 使用专用 `system:kube-proxy` 客户端证书+kubeconfig（最小 RBAC）；CoreDNS 默认使用 in-cluster ServiceAccount+ClusterRole（去 admin kubeconfig 挂载）；保留受控回退开关仅用于排障（默认关闭）。
- **D23（升级）**：drain/cordon/uncordon 为可选（默认关闭，避免无 PDB 环境阻塞），开启时支持超时/跳过 daemonset 等参数。

### 17.3 验收（可判定）
- **A45**：apiserver systemd/args 含 `--encryption-provider-config` 指向受管文件；配置文件存在且权限 0600；静态测试断言参数/模板/默认值；docs 含启用/轮换/回滚说明。
- **A46**：apiserver 启用 `--audit-policy-file`、`--audit-log-path`、`--audit-log-maxage/maxsize/maxbackup`（可配）；policy 模板存在；静态测试断言；docs 含路径与轮转说明。
- **A47**：kube-proxy 不再默认引用 `admin.conf`；生成/分发专用 kubeconfig（权限 0600）与最小 RBAC；静态测试断言无默认 admin.conf 绑定且 role/模板一致。
- **A48**：CoreDNS 默认不挂载 admin kubeconfig（使用 in-cluster SA）；静态测试断言模板不含 admin.conf volume/引用（默认路径）；docs 说明。
- **A49**：apiserver 含 `--kubelet-certificate-authority`（指向集群 CA）；静态测试断言。
- **A50**：证书续签闭环可执行：`make pki-renew`/playbook 能完成检查->续签->分发->重启受影响组件（按组件清单），幂等；静态测试+文档步骤。
- **A51**：PodSecurity admission 可配置且有安全默认（至少 baseline/enforce 可配）；静态测试断言 apiserver admission/配置。
- **A52**：提供可选 systemd/journald 日志轮转与资源护栏变量（默认保守、不破坏现有）；升级支持可选 drain/cordon/uncordon；有独立 etcd 备份/恢复入口（playbook/make 目标）；docs 更新。
- **A53**：提供真实多机生产验收清单（deploy/add-node/upgrade/rollback/pki-renew/CNI 数据面/DNS）与留痕模板；不声称未实测项通过。

### 17.4 任务落点
- T058 P0 secrets at-rest 加密；T059 P0 审计日志；T060 P1 kube-proxy 最小权限 kubeconfig；T061 P1 CoreDNS 去 admin 凭据；T062 P1 apiserver kubelet CA 显式校验；T063 P1 证书续签闭环；T064 P1 PodSecurity/Admission 基线；T065 P2 日志轮转+资源护栏；T066 P2 升级 drain/cordon + etcd 备份/恢复入口 + 真实验收清单。

