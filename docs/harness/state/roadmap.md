# 任务清单（Roadmap）· k8s 二进制 Ansible 部署

> 状态：**已复核定稿（v1.15，Planner，2026-11-27）**，取代 v1.14。上游：`spec.md`（G1–G13 / A1–A18 / C1–C15 / D1–D5 / R7）。
> v1.14 变更：新增 **T020 执行身份（普通用户 + 免密 sudo）**——用户补充需求，落点 spec C15 / A17 / D4。
> 已核现状：5 个入口 play 均 play 级 `become: true`、无 `/root` 硬编码、无显式 `sudo`/`su`，
> **代码层无需改造**；待补示例/文档、静态守卫与一次真实 become 实测。T001–T019 保持 done（不重置）。
> 计划任务数 **20**，`phase` 回到 `BUILDING` 承载增量，`active_task: T020`。
> v1.15 变更：新增 **T021 开源协议 MIT**（用户补充）。决策 D5；验收 A18；测试方式：静态（LICENSE/MIT 文本 + README 许可声明），
> QAgate normal。T001–T020 保持进度；计划任务数 **21**。
> v1.13 变更：**T016 → done（r1 = PASS），全部 19 个任务 accepted，项目 DONE**。独立复跑 `full_flow.sh`
> **310/0/2 ×2**（12m24s / 12m16s，归一化 diff **0 行**）；门禁 `lint` rc=0、`test-e2e` 62/0、
> `test-taints` 175/0、`test-add-node` 277/0/2、`test-upgrade` 307/0/2；牙齿 4 族全红（102/1 ×3、101/2）；
> 文档 886 变量零漂移。报告：`reports/T016-r1.md`。全量 `make test` 仍未跑（契约 §9.3 声明）。
> 唯一环境性发现：`full_flow.sh` **不保证并发安全**（两实例共用固定端口 + 按进程名清理会互杀，
> 本轮实测产生一次 224/86 假红，独占重跑即 310/0/2）——不影响验收，已列入非阻塞改进项。
> v1.12 变更：T016 **build 完成 → ready_for_eval**。`make test-e2e-full` **309/0/2 ×2**（归一化 diff 0 行，
> 约 12–13 分钟/次）；门禁 `lint` rc=0、`test-e2e` 62/0、`test-taints` 175/0、`test-add-node` 277/0/2、
> `test-upgrade` 307/0/2；新增第 17 个套件 `test-e2e-full`（311 条）。**验收摘要不变**；全量 `make test` 未跑。
> v1.11 变更：T016 → **in-progress**（生成者交付 `1ea6f55`；静态段 **100/0**；全流程首跑 **282/12/2**）。
> 12 条失败已定位为 **1 个根因 + 2 个测试缺陷**（node1 沙箱缺 `kube-proxy`、`ports` 空串误判、Cilium 断言路径），
> 收尾清单见 `state.yaml:next_action` 与 `handoff.md` 顶部。**T016 验收摘要不变**。
> v1.10 变更：T019 → done（r1 = PASS）；upgrade 268 → **305** 断言，全量预期 **16 套件 / 2583**（未重跑）；
> T019 r1 的 D1–D3 MINOR 并入 T016 顺手修。**剩余仅 T016**。
> v1.9 变更：T018 → done（r1 = PASS）；add-node 231 → **276** 断言，全量预期 **16 套件 / 2546**（未重跑）；
> T018 r1 的 D1–D3 MINOR 并入 T016 顺手修；T016 仍依赖 T017/T018/T019。
> v1.8 变更：T017 → done（r1 = PASS）；e2e 契约 31 → **59** 条，全量预期 **16 套件 / 2501 断言**（未重跑）；
> T017 r1 的 D1–D5 MINOR 并入 T016 顺手修。
> v1.7 变更：T015 → done（r1 = PASS）；新增 **T019**（T015 测试假绿/一致性加固），作为 T016 前置；
> 全量测试成本更新为 **15 套件 / 2473 断言 / ~82 分钟**。
> v1.6 变更：T014 → done（r1 = PASS）；新增 **T018**（T014 零影响快照/证书幂等加固），作为 T016 前置；
> 全量测试成本更新为 **14 套件 / 2205 断言 / ~71 分钟**。
> v1.5 变更：T013 → done（r1 FAIL → r2 = PASS，D1–D7 已关闭）；全量测试成本更新为
> **13 套件 / 1974 断言 / ~62 分钟**；记录 r2 遗留 MINOR（R2-D1–D4）。
> v1.4 变更：T012 → done（r1 = PASS）；新增 **T017**（e2e real 模式健壮性修复），作为 T016 的强制前置；
> 全量测试成本更新为 12 套件 / 1799 断言 / ~56 分钟。
> v1.3 变更：T009 → done；T010 验收按 spec v1.5 / R1 v1.4 **无镜像范式**重述（目标验收保留 + 受限项声明 + netns/veth VXLAN 下沉验证）。
> v1.2 变更：按评估报告 `T002-r1` 的 D4 更正「验证环境」事实（PID1=systemd、免密 sudo 可用、registry 不可达）。
> v1.1 变更：① T002「测试方式」由 molecule+testinfra 改为**沙箱前缀真实执行 + 接线/干跑断言**（验收摘要不变，受限项见契约）；
> ② 新增「验证环境」说明——容器/VM 类测试方式在当前环境不可执行，须按 R1 降级并显式声明。
> 每行格式：`ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate`
> 状态：`todo | in-progress | done | blocked`。QAgate：`normal`（逐任务独立评估）| `light`（阶段末统一评估）。
> **TDD 硬门禁**：任何任务在契约中必须先有会失败的测试；无测试不得置 `ready_for_eval`。
> 相关 spec 验收项在验收摘要中以 `[An]` 标注。

## 任务表

| ID | 状态 | 标题 | 交付物 | 验收摘要（可判定） | 依赖 | 测试方式 | QAgate |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T001 | done | 项目骨架与工具链 | `ansible.cfg`、`inventory/` 示例（k8s_master/etcd/k8s_node 分组）、`group_vars/`、`roles/` 空壳与命名约定、`playbooks/` 入口占位、`Makefile`（lint/syntax/test）、`.gitignore`（密钥/kubeconfig） | `--syntax-check` 全通过、`yamllint` 无 error、`make help` 列出 lint/syntax/test 目标、`git status` 不含任何密钥类文件 [A1]（`ansible-lint` 环境不可得，见 `repo-conventions.md` §8） | — | 静态：lint + syntax | normal |
| T002 | done | 主机准备 role（base） | `roles/base`（内核模块/sysctl/swapoff/时区-chrony/hosts/hostname/防火墙策略，按 os_family 分支，支持 RedHat+Debian） | 断言：swap off、目标内核模块已加载、关键 sysctl 值生效、NTP 同步、主机名与 hosts 正确；**同一 playbook 连跑两次第二次 `changed=0`**（例外需在契约声明）[A2]。**系统级项为本环境受限项**（须真机复验，契约 §5 已声明） | T001 | 沙箱前缀真实执行（内容/权限/**幂等复跑 `changed=0`**）+ `--list-tasks` 接线断言 + `--check` 干跑；不依赖容器/网络 | normal |
| T003 | done | 下载与代理 role | `roles/download`（URL+sha256 校验、代理环境变量、本地缓存/制品目录、已存在跳过） | 给定 url+sha256 能下载并校验成功；sha256 不符时任务**失败**；已存在则跳过（不改动）；设 `http_proxy` 时请求经代理（可用本地 mock 代理断言）；重复执行 `changed=0` [A3, C6] | T001 | 本地 HTTP mock + 断言脚本 + 幂等复跑 | normal |
| T004 | done | PKI / 证书 role | `roles/pki`（自建 CA、apiserver/kubelet/etcd/front-proxy/SA/admin 证书） | 每个证书 `openssl x509 -text` 的 SAN 覆盖 VIP 与全部 master/节点名；私钥权限 600；**重跑不覆盖仍有效的既有证书**（内容哈希不变）[A4] | T003 | 断言脚本（openssl 校验 SAN/有效期/权限）+ 幂等复跑 | normal |
| T005 | done | etcd 集群 role | `roles/etcd`（二进制 + systemd，奇数成员） | 3 成员 etcd `endpoint health` 全部 healthy、`member list` 为 3；重启任一成员后集群恢复 healthy [A5] | T004 | 集群断言脚本 + 重启演练 | normal |
| T006 | done | 控制面高可用 role（LB + VIP） | `roles/haproxy`、`roles/keepalived`（`ha_mode=kube-vip` 可切换） | VIP 可达且 `curl -k https://<VIP>:6443/healthz` 返回 ok；停掉持有 VIP 的 master 后 VIP 漂移到另一 master 且仍返回 ok [A6, D1] | T002, T003 | 集群断言 + 故障注入（停/起节点） | normal |
| T007 | done | 控制平面组件 role | `roles/kube-apiserver`、`roles/kube-controller-manager`、`roles/kube-scheduler` | 三组件 systemd active+enabled；`kubectl get --raw /healthz` 与 `/readyz` 为 ok；apiserver 安全默认生效（`--anonymous-auth=false`、RBAC 授权）[A7, C11] | T004, T005, T006 | 集群断言 + 配置文件/进程参数断言 | normal |
| T008 | done | 运行时与节点组件 role | `roles/containerd`、`roles/kubelet`（+runc、CNI plugins、cgroup driver=systemd） | containerd、kubelet systemd active；`crictl info` 返回正常且 CRI 端点可连通；kubelet 启动后节点出现在 `kubectl get nodes`（可能 NotReady，CNI 未就绪）[A8] | T002, T003, T004 | molecule（容器内验证配置）+ 集群断言 | normal |
| T009 | done | kube-proxy role | `roles/kube-proxy`（DaemonSet 或二进制二选一，契约内声明） | kube-proxy 在全部 node 运行；创建 Service 后 ClusterIP 可访问 [A9]（无镜像范式：netns 内真实 etcd/apiserver/kube-proxy + 手工 Service/EndpointSlice 指向本地 mock；`curl <ClusterIP>` 必须 200 且响应体来自 mock，端点移除→失败→恢复成功） | T008 | 沙箱 netns 真实进程 + ClusterIP 实测 + 宿主零污染断言 | normal |
| T010 | done | Cilium CNI role | `roles/cilium`（helm/manifest + 变量化版本与参数，默认 VXLAN、保留 kube-proxy） | **目标验收**：`cilium status` healthy；跨节点两个 Pod 互相 ping/HTTP 成功；`kubectl get nodes` 全部 Ready [A10, D2]。**本环境无镜像/registry 不可达 → 目标项为受限项**，实际可判定面：①渲染产物与变量一致（版本/VXLAN/`kubeProxyReplacement=false`/集群名与 ID/Pod CIDR/API endpoint），清单可解析且 `--syntax-check` 通过；②netns+veth 双节点拓扑上按渲染参数真实建立 VXLAN 隧道，跨 netns ICMP/HTTP 成功（内核数据面，非 Pod 网络）；③连跑两次 `changed=0`；④契约 §5 逐项声明「cilium-agent/Pod/Node Ready 未验证」并给真机复验步骤 | T009 | 静态/渲染断言 + netns/veth VXLAN 数据面 + 幂等复跑（无镜像范式） | normal |
| T011 | done | kubeconfig / RBAC / 核心附加组件 role | `roles/cluster-addons`（admin&kubelet kubeconfig、CoreDNS、必要 RBAC） | **目标验收**：admin kubeconfig 可用于本机 `kubectl`；CoreDNS 全部 Pod Running；集群内 DNS 解析（`nslookup kubernetes.default`）成功 [A11]。**无镜像范式下的可判定面**：①admin/kubelet kubeconfig 由 role 签发，对**真实沙箱 apiserver** 验证 TLS 认证 + RBAC 正反例（`kubectl auth can-i` 允许/拒绝）；②CoreDNS 用**官方二进制制品**（非镜像，复用 `roles/download` + sha256）按 role 渲染的 Corefile **真实启动**，用 `dig` 验证 `kubernetes.default`/Service A 记录、上游转发与 `ready`；③连跑两次 `changed=0`；④fail-fast（kubeconfig 缺 CA/证书与 CA 不匹配、RBAC 越权自检）；⑤**受限项**：CoreDNS Pod Running / 集群内 DNS 为未验证，真机复验步骤入契约 §5 | T010 | 真实 apiserver 认证/RBAC + CoreDNS 二进制真实解析 + 幂等复跑（无镜像范式） | normal |
| T012 | done | 集群验证与冒烟测试套件 | `tests/e2e/smoke.sh`（`--static-only` / `--mode sandbox` / `--mode real`）+ `tests/e2e/test_smoke_contract.sh`（31 断言）+ `README.md`；Makefile `test-e2e` / `smoke-e2e` | **目标验收**：一条命令判定全部节点 Ready、系统 Pod 全 Running、集群内 DNS、跨节点 Pod 互通，输出 `PASS/FAIL/SKIP` + `RESULT` 与退出码 [A12, C14]。**已验（sandbox）**：真实 etcd/apiserver/containerd/kubelet → `node1` 注册且 Ready 条件有 reason；kubeconfig 身份与 RBAC 正反例；CoreDNS 真解析 `kubernetes.default=10.96.0.1`；`--mode real` 实现前三项目标项。**受限**：系统 Pod Running / kube-dns ClusterIP / 跨节点互通无镜像未验（固定 3 条 SKIP + 真机 `--mode real`） | T011 | sandbox 全链路冒烟 + 契约套件 + 重复运行一致性（30/0/3 SKIP；31/0 ×2） | normal |
| T013 | done | 调度约束：业务仅落 node | `roles/taints`（污点/角色标签，变量化 + 幂等 + `--check`）+ `playbooks/taints.yml` + `tests/taints/`（175 断言）+ 示例工作负载清单 | **目标验收**：控制面节点带 `NoSchedule` 污点与角色标签；不带 toleration 的示例工作负载多副本全部调度到 node（0 副本落 master）[A13, G8]。**已验（sandbox）**：真实 apiserver + 真实 kube-scheduler + 真实 kubelet，污点/标签经 API 读回；带污点时 pinned Pod Pending（untolerated taint），移除污点后同类 Pod 真实绑定 `cp1`（牙齿）；`--check` rc=0/changed=0，二次真实应用 `changed=0`。**受限**：Pod 无镜像不 Running（只验 `spec.nodeName`）、`cp1` 为合成 Node 对象、单 worker，真机步骤见契约 §5 | T012 | 真实 scheduler 绑定断言 + 污点/标签 API 读回 + 幂等/`--check` + fail-fast 三组 | normal |
| T014 | done | 加节点流程 | `playbooks/add-node.yml`（真实入口，`serial: 1`）+ `roles/add-node`（validate/cert/verify）+ `tests/add-node/`（231 断言）+ 文档 | **目标验收**：未初始化新 node 执行剧本后 Ready 且系统 Pod 正常；重复执行 `changed=0`；既有控制面/节点无重启无配置变更 [A14, G9]。**已验（sandbox）**：真实 kubelet 注册 `node2`、`Ready=False/KubeletNotReady` 有 reason、身份 `system:node:node2`、RBAC 正反例；二次 `changed=0`；既有 node1/apiserver/etcd 的 PID/启动时间/内容哈希/Node UID 全不变；6 组 fail-fast；`--check` rc=0。**受限**：系统 Pod 不 Running（SKIP=2）、单宿主双运行时、无 systemd handler、`preissued` 路径未端到端，真机步骤见契约 §5 | T012（T008 的 node 路径复用） | 端到端沙箱（真实 kubelet join + 零影响快照 + 幂等复跑） | normal |
| T015 | done | 版本升级与回滚 | `roles/upgrade`（validate/backup/binaries/verify/rollback）+ 真实 `playbooks/upgrade.yml` + `tests/upgrade/`（268 断言）+ 文档 | **目标验收**：升级一个 minor 版本（升级前自动备份 etcd/证书），升级后版本已变更且全部节点 Ready；按文档回滚回到原版本且集群仍 Ready [A15, G10, D3]。**已验（sandbox）**：`etcdctl snapshot save/status` + PKI/kubeconfig/SHA256SUMS，备份失败 abort；1.31.0→**1.32.13** 真实二进制（sha256 校验）；运行中 apiserver `/version`、kubelet 与 `nodeInfo.kubeletVersion` 真实变更；`snapshot restore`+数据目录换入回滚，`/version` 回旧、ConfigMap 随 etcd 回滚消失；二次 `changed=0`；`--check` 不落盘；6 类 fail-fast。**受限**：单宿主单节点、etcd 单成员、无 CNI（Ready=False 有 reason）、无 systemd 启停（`manage_service=true` 未验），真机步骤见契约 §5 | T014 | 端到端沙箱（真实备份/升级/回滚 + 版本读回 + 幂等） | normal |
| T016 | done | 端到端验收与使用文档 | `tests/e2e/` 全流程脚本、`docs/` 使用手册（inventory 填写、变量说明、代理/离线、加节点、升级、回滚、已知限制） | 从干净 inventory 按 README 快速开始流程可一条命令得到可用 HA 集群；文档覆盖全部可配置项与已知限制；**T013/T014/T015 的验收在同一轮全流程中全部复现通过** [A16]。**已验（r1 PASS，主会话代评）**：`full_flow.sh` **310/0/2 ×2**（12m24s / 12m16s，归一化 diff **0 行**，静态段 103/0）；真实 TLS etcd、apiserver `/version`、1.31→1.32.13 升级与 etcd 快照回滚、`/healthz=ok`、node1/node2 真实注册均成立；`--check` rc=0、二次 `changed=0`；`docs/usage.md` 12 节 + 30 代码块、`docs/variables.md` 886 变量零漂移、已知限制 9 条、README 快速开始；牙齿 4 族全红（102/1 ×3、101/2）；门禁 lint rc=0 / e2e 62/0 / taints 175/0 / add-node 277/0/2 / upgrade 307/0/2；宿主零污染（端口/`/etc/kubernetes`/kernel.panic/slice 全恢复）。**受限/未验证**：全量 `make test` 未跑（约 85 分钟，契约 §9.3）；系统 Pod 不 Running、真机多节点/多成员 etcd 见契约 §5；`full_flow.sh` 并发不安全（假红已定性） | T013, T015, T017, T018, T019 | 端到端全流程（干净环境重跑） | normal |
| T020 | in-progress | 执行身份：普通用户 + 免密 sudo | `inventory/hosts.example`（非 root 示例）、`docs/usage.md`（前置条件/inventory 节）、`tests/e2e/`（静态守卫 + 沙箱 become 实测） | **目标验收**：①5 个入口 play 均 play 级 `become: true`（静态断言，含 `site.yml` 引入的子 play）；②仓库无 `/root` 硬编码、无显式 `sudo`/`su`（静态断言，排除注释/文档示例）；③`inventory/hosts.example` 给出 `ansible_user=<普通用户>` + NOPASSWD 注释，`docs/usage.md` 写明 `ansible_become_method/password` 与「`delegate_to: localhost` 的 verify 任务继承 become，控制端也需 sudo」；④沙箱内以 `ansible_user=zhangsan`（`ansible_connection=local`）+ `become: true` 对 `roles/base` 实跑：首次 `changed>0` 且落盘属主 root，二次 `changed=0`；⑤缺免密 sudo 时失败信息含 `ansible_become_password`/`-K` 提示（负例）；⑥`make lint` rc=0，已有套件计数不回退 [A17, C15, D4] | T016 | 静态断言 + 沙箱真实 become 实测 + 幂等复跑 + 负例 | normal |
| T021 | todo | 开源协议 MIT | `LICENSE` + 根 `README.md` 许可声明 | **目标验收**：①`LICENSE` 存在且标准 MIT 文本（版权 `laazua`（2026））；②`README.md` 含许可声明；③新增依赖/代码须 MIT/Apache-2.0 兼容（D5）；④`make lint` + `test-e2e-full` 不回退 [A18] | - | 许可文件/文档 + 静态断言 | normal |
| T017 | done | e2e real 模式健壮性修复 | `tests/e2e/smoke.sh` + `test_smoke_contract.sh`（59 断言）+ `tests/e2e/README.md` | **目标验收**：①`--mode`/`--image`/`--kubeconfig` 缺值 → `rc=2` 立即退出（不挂起）；②real 模式 API 不可达或 kubectl 查询为空 → FAIL（禁止 `0/0` 空集恒真 PASS）；③`--image` Job 被拒 → FAIL（不得降级 SKIP）；④清理失败影响最终 RESULT；⑤`make test-e2e` 全绿且 sandbox 计数不回退（30/0/3、契约 ≥31）[A12, C14, R7]。**已验**：契约 **59/0** ×2（328s/327s，内层 sandbox 30/0/3）；缺值 4 组 rc=2 且 19–22ms 退出；stub kubectl 五态（unreachable/empty-nodes/empty-pods/rc-fail）→ `RESULT=FAIL` rc=1 且无 `0/0`；Job Forbidden → FAIL 带 `Forbidden` 且不打 SKIP；cleanup 故障注入 → `RESULT=FAIL`；SKIP 恰好 3 条且名称匹配；牙齿 5/5 全红；`make lint` rc=0。**受限/未验证**：real 成功路径需真机；全量 `make test` 未重跑（以 lint + taints 175/0 + add-node 231/0/2 替代）；D1–D5 MINOR（sandbox 两处 kubectl 无 `--request-timeout`、`PASS>=15` 未固化 30、`k8s_service_cidr` fallback 死键、kubectl 不可执行误报「API 不可达」、无 RESULT 仅断言 `--mode`）并入 T016 顺手修 | T012 | 负例测试（错误 kubeconfig / 缺参 / 坏镜像）+ 契约套件连跑两次 | normal |
| T018 | done | T014 零影响/证书幂等加固 | `roles/add-node/`（validate/cert/verify 补强）+ `tests/add-node/`（276 断言）| **目标验收**：①零影响快照空值/哨兵/缺键**显式 FAIL 并打印键名**；②证书幂等**内容级**（sha256 基线；leaf 篡改自愈、CA 被替换显式失败）；③D3–D8 关闭；④计数只增不减且两次一致 [A14, C14]。**已验**：`make test-add-node` **276/0/2** ×2（归一化 diff 4 行，仅缓存目录名）；负例注入 `node1_obj`/`apiserver_start`/`kubepods_loaded` 空值被判无效；leaf 篡改 → changed>0 自愈 → 复跑 0；CA 替换 → rc≠0 且不覆盖；`--check`（cert/verify 读路径）rc=0/changed=0/零写入；牙齿 4 家族全红（守卫/内容哈希/check 守卫/CA 篡改）。**受限/未验证**：全量 `make test` 未跑（以 lint + e2e 59/0 + node 291/0 替代）；自愈后沙箱不重启 kubelet；D1 MINOR（D6 静态断言为文本存在型、无牙齿）与 D2/D3 并入 T016 | T014 | 最小复现 + 负例测试 + 幂等复跑 | normal |
| T019 | done | T015 测试假绿/一致性加固 | `tests/upgrade/`（305 断言）+ `roles/upgrade/` 条件/任务名 + 两份 README + T015 §5 | **目标验收**：①D1 E7/E8 真实执行制品 sha256/版本断言（bin 目录放真实旧二进制）；②D2 回滚证据取任务结果行（不得被 `skipping:` 命中）；③D3/D4 恒真断言消除；④D5 `upgrade_needed=false` 不裁剪旧备份；⑤D6 无 `item` 模板告警；⑥D7 多成员回滚覆盖项文档化；⑦D8 PKI/kubeconfig 降为辅助证据；⑧计数只增不减且两次一致 [A15, C14]。**已验**：`make test-upgrade` **305/0/2** ×2（归一化 diff **0 行**）；E7/E8 日志含 `did not match`/`制品版本不符`/`upgrade:binaries`；D5 负例 `changed=0` 且不删备份、正例仍裁剪；`task_status` 合成日志自检；牙齿 5 变异家族全红（E7/E8 空 bin、去 `upgrade_needed`、`task_status` 回退 grep、跳过 etcd restore、任务名回 `item`）。**受限/未验证**：全量 `make test` 未跑（以 lint + control-plane 269/0 + node 291/0 替代）；多成员回滚、`manage_service=true`、kubepods 新建 slice 实测 0；D1 MINOR（`task_status` 依赖 default callback）与 D2/D3 并入 T016 | T015 | 负例最小复现 + 真实执行证据 + 幂等复跑 | normal |

> 注：T013 与 T014 **可并行**（互不依赖）；T016 依赖 T013/T015 与 **T017** 完成，故为主线的终点。
> 注（v1.12，2026-11-24）：**T016 build 完成**（`ready_for_eval`）。首跑 282/12/2 的 12 条已全部关闭：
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

## 备注与已知限制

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
