# 契约：Playbook 运维入口

## 通用约定

- 所有入口位于 `playbooks/`，使用 `ansible-playbook -i <inventory> <playbook>` 执行。
- 所有 playbook 必须支持 `--check` 模式下的静态预检（受限于系统变更任务时可部分跳过，但不得误报成功）。
- 所有 playbook 必须幂等：同一 inventory 连续执行两次，第二次不得造成破坏性变更。
- 失败时必须输出失败 role/task 与可操作错误信息（FR-014）。

## 入口清单

| Playbook | 目的 | 关键输入 | 成功判据 | 失败判据 |
|----------|------|----------|----------|----------|
| `playbooks/site.yml` | 全量部署集群 | inventory + group_vars | 所有 master/node 达到 Ready；控制面入口可用；Cilium 正常；master 不可调度业务 | 任一关键组件未就绪、健康检查失败、版本不匹配 |
| `playbooks/scale.yml` | 新增 worker 节点 | inventory 中新增 `node` 主机；`--limit <new-node>` | 新节点加入集群并 Ready；可调度 | 节点前置检查失败、证书/加入失败、节点 NotReady |
| `playbooks/upgrade.yml` | 集群升级 | `target_kubernetes_version`（及相关组件版本）；健康集群 | 版本达到目标；控制面/节点健康检查通过 | 版本跳级不支持、前置检查失败、滚动升级中断且未收敛 |
| `playbooks/renew-k8s-certs.yml` | K8s 证书续签 | 证书续签参数（可选指定组件/阈值） | 关键证书到期时间更新；控制面通信正常 | 证书生成/分发失败；组件重载失败 |
| `playbooks/renew-ssh-ca.yml` | SSH CA 用户证书续签 | SSH CA 签发输入（CA 路径/签发参数） | 新用户证书签发成功；Ansible SSH 访问恢复 | CA 输入缺失、签发失败、登录验证失败 |

## 升级契约（FR-011）

- 输入必须满足：`target_version == current_patch+` 或 `target_minor == current_minor+1`。
- 跨多个 minor：必须 `BLOCKED`，不得开始滚动。
- 顺序：preflight → 备份提示/状态快照 → master 逐个 → worker 分批 → 验证。

## 扩容契约（FR-010）

- 仅接受 `role=node` 的新增主机进入 scale 流程。
- 新增 master 不在本契约范围（需单独设计）。
- 重复执行同一已加入节点：必须收敛（无破坏性变更）。
