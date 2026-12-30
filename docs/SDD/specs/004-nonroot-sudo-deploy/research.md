# 研究与决策：使用普通用户完成 SSH CA 免密与集群部署

## 决策 1：两阶段执行模型
- **Decision**：root 仅执行 `playbooks/bootstrap.yml`（一次性）；之后 inventory 切换为普通部署用户执行 site/scale/upgrade/renew。
- **Rationale**：满足 FR-001/FR-004，最小化 root 暴露面。
- **Alternatives considered**：全程 root（拒绝）；假设用户已存在不做引导（不贴合现状）。

## 决策 2：部署用户与 sudo
- **Decision**：默认部署用户 `deploy`，配置 `NOPASSWD` sudo；用户名/公钥/组可变量化。
- **Rationale**：满足 FR-002/FR-006，可复用。
- **Alternatives considered**：交互式 sudo 密码（拒绝，不利自动化）。

## 决策 3：SSH CA 凭据
- **Decision**：为普通部署用户签发 SSH 用户证书；CA 私钥外部提供，仓库不存储。
- **Rationale**：满足 FR-003/FR-007。
- **Alternatives considered**：静态密码登录（拒绝）。
