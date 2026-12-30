# 契约：验证与验收

## 静态门禁（必须通过）

```bash
bash scripts/verify.sh
```

> 说明：`scripts/verify.sh` 会自动检测 `/home/zhangsan/ansible` 下的 `ansible-playbook`；`ansible-lint` 未安装时会明确 `SKIP`，其余门禁仍需通过。

## 角色/契约测试

```bash
molecule test -s <role-scenario>   # 按 role 场景执行
pytest -q tests/integration        # 变量/契约/清单校验（按实现落地）
```

## 集成验收（环境具备时）

| 场景 | 命令/动作 | 预期结果 |
|------|-----------|----------|
| 全量部署 | 执行 `site.yml` | 所有节点 Ready；VIP 可访问；业务 Pod 仅落在 worker |
| 幂等 | 重复执行 `site.yml` | 无破坏性变更；结果收敛 |
| 扩容 | 执行 `scale.yml --limit <new-node>` | 新节点 Ready 可调度 |
| 升级 | 执行 `upgrade.yml`（patch 或 +1 minor） | 版本正确；健康检查通过 |
| 跳级阻断 | 设置跨多个 minor 目标版本 | preflight 阻断并报错 |
| K8s 证书续签 | 执行 `renew-k8s-certs.yml` | 关键证书更新时间更新；集群通信正常 |
| SSH CA 续签 | 执行 `renew-ssh-ca.yml` | 新用户证书可登录；自动化访问正常 |

## 验收证据

- 命令输出日志（lint/syntax/test/playbook）
- `kubectl get nodes -o wide` 结果
- 控制面 VIP 访问检查结果
- 证书到期时间前后对比（续签场景）
- 升级前后版本对比
