# 研究与决策：配置项收敛

## 决策 1：唯一用户配置入口
- **Decision**：用户只修改 `inventories/<env>/hosts.ini` 与 `inventories/<env>/group_vars/all.yml`。
- **Rationale**：满足 FR-001/SC-001，降低漏配。
- **Alternatives considered**：分散到多个 group_vars/role vars（拒绝，门槛高）；引入新配置生成器（拒绝，超出范围）。

## 决策 2：必填/可选分区
- **Decision**：`all.yml` 按“必填（必须修改）/可选（有默认值）”分区；README 给出最少配置清单。
- **Rationale**：满足 FR-002/FR-005/SC-002。
- **Alternatives considered**：仅文档说明不重组文件（拒绝，仍易漏）。

## 决策 3：默认值与校验
- **Decision**：可选项保留默认值；preflight 对关键必填项（VIP、版本、checksum 占位符）给出明确失败。
- **Rationale**：满足 FR-003/FR-006/边界情况。
- **Alternatives considered**：静默使用占位符（拒绝，运行期失败难定位）。
