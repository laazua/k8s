# 研究与决策：更新项目使用文档

## 决策 1：入口文档位置
- **Decision**：使用仓库根目录 `README.md` 作为主入口文档，`docs/operations.md` 保留为运维细节。
- **Rationale**：符合用户查找习惯，降低上手成本。
- **Alternatives considered**：仅更新 `docs/operations.md`（入口不明显，拒绝）。

## 决策 2：内容范围
- **Decision**：覆盖前置条件、配置、部署/扩容/升级/续签、验证、排障、支持矩阵与安全注意事项。
- **Rationale**：直接对应 FR-001~FR-008 与 US1-US3。
- **Alternatives considered**：只写部署命令（无法支持运维场景，拒绝）。

## 决策 3：事实来源
- **Decision**：所有命令/路径以现有仓库实际文件为准（`playbooks/`、`inventories/sample/`、`scripts/verify.sh`）。
- **Rationale**：避免文档漂移，满足 SC-003。
- **Alternatives considered**：写理想化命令（风险高，拒绝）。
