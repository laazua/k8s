# 快速验证指南：Kubernetes 二进制部署自动化平台

本指南用于验证规划产物对应的交付能力（部署/扩容/升级/续签）。它是验收路径，不包含完整实现代码。

## 1. 前置条件

- 控制端：Linux/macOS，已安装 Python 3.10+、Ansible Core 2.16+、`ansible-lint`、`yamllint`。
- 目标主机：满足声明兼容矩阵（RHEL 8/9 系列或 Debian 11/12、Ubuntu 20.04/22.04/24.04），具备 SSH 与 sudo 权限，网络互通。
- HA 基线：3 个 master + 至少 1 个 worker；已规划控制面 VIP。
- 已准备：版本号、二进制下载地址/校验和、代理（如需）、SSH CA 签发材料（续签场景）。

## 2. 准备配置

1. 复制 `inventories/sample` 为实际环境 inventory。
2. 填写 `hosts.ini`（masters/nodes 分组）。
3. 填写 `group_vars/all.yml`：版本、`control_plane_vip`、CIDR、代理、校验和。
4. 将敏感材料放在仓库外或 Vault 中，不提交到仓库。

参考契约：`contracts/inventory-schema.md`、`contracts/playbook-contract.md`。

## 3. 静态验证（TDD 门禁）

在仓库根目录执行：

```bash
bash scripts/verify.sh
```

等价手动命令（本机 Ansible 安装在 `/home/zhangsan/ansible` 时）：

```bash
yamllint -c tests/lint/.yamllint.yml .
PYTHONPATH=/home/zhangsan/ansible /home/zhangsan/ansible/bin/ansible-playbook --syntax-check -i inventories/sample/hosts.ini playbooks/site.yml
python3 -m pytest -q tests/integration
```

**预期**：`scripts/verify.sh` 输出 `OK`；`ansible-lint` 若未安装会明确 `SKIP`。

## 4. 角色/契约测试

```bash
molecule test -s preflight
molecule test -s containerd
pytest -q tests/integration
```

**预期**：关键角色场景通过；inventory/变量契约测试通过。

## 5. 部署验收（US1）

```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/site.yml
```

验收检查：

```bash
kubectl --kubeconfig <生成的kubeconfig> get nodes -o wide
kubectl --kubeconfig <生成的kubeconfig> get pods -A
```

**预期**：
- 所有节点 `Ready`。
- 控制面 VIP 可访问 apiserver。
- 常规业务 Pod 不调度到 master（SC-004）。
- containerd 与 Cilium 组件运行正常。

## 6. 幂等性验收

重复执行：

```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/site.yml
```

**预期**：无破坏性变更；关键任务结果为 `ok`/收敛状态。

## 7. 扩容验收（US2）

在 inventory 新增 worker 后执行：

```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/scale.yml --limit <new-node>
```

**预期**：新节点 `Ready` 且可调度；现有节点无异常。

## 8. 升级验收（US3）

将目标版本设置为同 patch 或高一个 minor 后执行：

```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/upgrade.yml
```

**预期**：版本升级到目标值；集群健康检查通过（SC-006）。

跳级验证：将目标版本设置为跨多个 minor，执行后应被 preflight 阻断并给出原因。

## 9. 续签验收（US4）

Kubernetes 证书续签：

```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/renew-k8s-certs.yml
```

**预期**：关键证书（控制面、etcd、kubelet 相关、管理 kubeconfig）到期时间更新；集群通信正常。

SSH CA 用户证书续签：

```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/renew-ssh-ca.yml
```

**预期**：运维/Ansible 使用的新 SSH 用户证书可登录目标节点。

## 10. 证据采集

保存以下证据用于评审：
- lint/syntax/test/playbook 日志
- 节点与 Pod 状态
- 升级前后版本
- 续签前后证书有效期
- 失败场景的错误输出（用于验证可定位性）
