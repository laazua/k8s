# 数据模型：更新项目使用文档

## 实体 1：UsageDocument（使用文档）

| 字段 | 说明 | 校验 |
|------|------|------|
| `title` | 文档标题 | 非空 |
| `purpose` | 项目用途/范围 | 明确二进制部署、Ansible、HA 等关键能力 |
| `prerequisites` | 前置条件 | 包含控制端/目标主机/权限/网络 |
| `config_guide` | 配置说明 | 包含 inventory、group_vars、版本、VIP、代理、校验和 |
| `operations` | 操作步骤 | 覆盖部署/扩容/升级/K8s 证书续签/SSH CA 续签 |
| `verification` | 验证方式 | 包含 `scripts/verify.sh` 与集群检查 |
| `troubleshooting` | 排障指引 | 至少覆盖工具缺失、连接失败、版本不支持 |
| `security_notes` | 安全说明 | 明确敏感信息不入库 |

## 实体 2：OperationScenario（运维场景）

| 字段 | 说明 | 校验 |
|------|------|------|
| `name` | 场景名 | 部署/扩容/升级/K8s 证书续签/SSH CA 续签 |
| `entrypoint` | 入口命令/文件 | 必须对应真实 playbook |
| `inputs` | 必要输入 | 明确 inventory/变量 |
| `expected_result` | 预期结果 | 可验证 |

## 关系

- `UsageDocument 1 --- N OperationScenario`
