# Spec Kit 简体中文 Preset（zh-CN）

为 GitHub Spec Kit 提供简体中文（zh-CN）本地化预设，在尽量保持官方工作流语义不变的前提下，将规格、规划、任务、检查清单、项目宪章以及相关人类可读输出本地化为简体中文。

> 设计原则：**翻译描述，不翻译协议。**

当前开发源码要求 Spec Kit `>=1.4.6`。

## 功能

- 将 `spec.md`、`plan.md`、`tasks.md`、checklist、constitution 等核心文档模板本地化为简体中文。
- 约束 `research.md`、`data-model.md`、`quickstart.md` 等规划流程动态生成的文档使用简体中文。
- 为 `/speckit.specify`、`/speckit.clarify`、`/speckit.plan`、`/speckit.tasks`、`/speckit.checklist`、`/speckit.analyze`、`/speckit.constitution`、`/speckit.implement`、`/speckit.converge` 增加简体中文输出约束。
- 保留机器可读标识和技术协议，例如 `FR-001`、`SC-001`、`US1`、`T001`、`CHK001`、`[P]`、文件路径、代码标识符、HTTP 方法、API 路径等。
- 命令覆盖使用 `wrap` 策略，提供中文命令描述与输出约定，复用核心命令正文和脚本，并保留上游的后续步骤配置。

## Installation / 安装

Preset 应在已经通过 `specify init` 初始化的 Spec Kit 项目中安装。若需要中文命令或 skill，请选择支持 preset 命令覆盖的 agent 集成。`generic` 集成不会注册这些命令或 skill 覆盖。

### 安装稳定版本

通过 [GitHub Latest Release](https://github.com/lin52025iq/spec-kit-preset-zh-cn/releases/latest) 的 `latest.zip` 附件安装最新稳定版：

```bash
specify preset add --from https://github.com/lin52025iq/spec-kit-preset-zh-cn/releases/latest/download/latest.zip
```

该地址会随 GitHub 标记为 Latest 的正式版本更新。社区目录提交使用对应版本的固定 ZIP 地址，便于核对发布包。

### 开发环境安装

如果需要测试仓库中的未发布改动，可以克隆仓库后使用开发模式：

```bash
specify preset add --dev /path/to/spec-kit-preset-zh-cn
```

安装完成后查看状态：

```bash
specify preset list
specify preset info zh-cn
```

## 验证

确认中文模板已经取得解析优先级：

```bash
specify preset resolve spec-template
specify preset resolve plan-template
specify preset resolve tasks-template
specify preset resolve checklist-template
specify preset resolve constitution-template
```

然后在所用的 agent 中调用中文命令。以下是典型工作流：

```text
/speckit.constitution
/speckit.specify <功能描述>
/speckit.clarify
/speckit.plan
/speckit.tasks
/speckit.checklist
/speckit.analyze
/speckit.implement
/speckit.converge
```

预期生成或更新的人类可读文档内容均为简体中文，包括：

```text
.specify/memory/constitution.md
specs/<feature>/spec.md
specs/<feature>/plan.md
specs/<feature>/research.md
specs/<feature>/data-model.md
specs/<feature>/quickstart.md
specs/<feature>/tasks.md
specs/<feature>/checklists/*.md
```

代码、API、路径以及 `FR-001`、`SC-001`、`US1`、`T001` 等机器可读标识应保持原始形式。

## 适合使用的场景

这个 Preset 适合：

- 团队继续使用官方 Spec Kit CLI 和 SDD 工作流，但希望规格与设计文档主要使用简体中文。
- 项目需要中文需求、计划、任务和分析内容，同时保留代码、API、路径和稳定标识符的原始形式。
- 希望通过独立 preset 获得中文体验，而不是维护 Spec Kit 的中文 fork。

## 不适合使用的场景

这个 Preset 不适合：

- 项目要求所有 Spec Kit 产物统一保持英文。
- 需要修改 Spec Kit 核心业务流程、命令行为或脚本实现，而不仅仅是本地化模板和人类可读输出。
- 希望翻译代码标识符、API 字段、文件路径或其他机器可读协议。

## 翻译来源与本地化规则

`templates/` 中的五份模板译自 [GitHub Spec Kit v1.4.6 的英文模板](https://github.com/github/spec-kit/tree/v1.4.6/templates)，保留章节结构、示例和工作流规则。更新译文时，先对照目标版本的上游源文件。

`commands/` 使用 `{CORE_TEMPLATE}` 合成当前安装版本的官方命令正文。包装器只约定面向人的输出语言，并保留上游工作流用到的固定格式和可识别标记。

以下内容保持英文或原始形式：

- 源代码与代码标识符
- 文件路径与命令
- HTTP 方法与 API 路径
- Schema 字段
- 稳定机器标识符，例如 `FR-001`、`SC-001`、`US1`、`T001`
- 核心命令规定的固定格式，例如 `[NEEDS CLARIFICATION: …]`、`## Clarifications`、`### Session YYYY-MM-DD`、`- Q: … → A: …` 和 `## Phase N: Convergence`
- 库、框架、产品的正式名称

技术术语首次出现时可以采用“中文名称（English Term）”，后续优先使用中文。

## 提供的覆盖

### Templates

- `spec-template`
- `plan-template`
- `tasks-template`
- `checklist-template`
- `constitution-template`

### Commands

- `speckit.specify`
- `speckit.clarify`
- `speckit.plan`
- `speckit.tasks`
- `speckit.checklist`
- `speckit.analyze`
- `speckit.constitution`
- `speckit.implement`
- `speckit.converge`

## 版本与更新

版本发布遵循语义化版本号。发布新版本时：

1. 更新 `preset.yml` 中的版本号和 `CHANGELOG.md`，并提交改动。
2. 创建并推送匹配的正式版本标签。例如清单版本为 `0.0.4` 时，执行：

   ```bash
   git tag v0.0.4
   git push origin v0.0.4
   ```

3. [发布工作流](.github/workflows/release.yml) 会核对标签与清单版本，打包该标签的预设，生成 Release 说明，上传 `latest.zip` 并将 Release 标记为 Latest。
4. 确认安装链接已指向新版本。向上游提交 Preset Submission Issue 时，填写对应版本的固定 ZIP 地址。

## License

MIT
