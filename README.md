# agent-skills-tool

一个跨平台的 Agent Skills 安装工具，支持 Codex / Claude Code / Gemini CLI。

## 安装

```bash
npm i -g agent-skills-tool
```

## 开发

```bash
npm run typecheck
npm run build
```

## 用法

```bash
agent-skills-tool -i /path/to/skill
agent-skills-tool -i /path/to/skill /path/to/project
agent-skills-tool -i /path/to/skills-dir                 # 批量：目录下每个含 SKILL.md 的子目录都会被安装
agent-skills-tool -i https://github.com/owner/repo --subdir skills/my-skill
agent-skills-tool -i owner/repo --subdir skills/my-skill
agent-skills-tool -i https://github.com/owner/repo/tree/main/skills/my-skill
agent-skills-tool -r my-skill
agent-skills-tool -r my-skill /path/to/project
```

### 批量安装

传入的路径（或 `--subdir` 指向的目录）根部若没有 `SKILL.md`，工具会扫描其一层子目录，把每个含 `SKILL.md` 的子目录都当作一个 skill 安装。冲突处理与单个安装相同（`--force`、`--merge` 会作用到批量中的每一个）。

[spec-driven-dev](skills/spec-driven-dev/SKILL.md) 默认允许单人交付，按需使用同级技能。
[代码评审](skills/code-review/SKILL.md)和[业务验收](skills/validation/SKILL.md)可分别执行。
只有可选的重复扫描依赖本地 jscpd 4 或 5。

### 按任务选用技能

[using-superpowers](skills/using-superpowers/SKILL.md) 列出了常见交付目标和对应入口。
安装器负责复制文件。是否选中技能取决于客户端实际加载的版本、用户请求和项目指令。
单独诊断用 [debugging](skills/debugging/SKILL.md)，审改动用 [code-review](skills/code-review/SKILL.md)，
验收用户结果用 [validation](skills/validation/SKILL.md)。只要一个阶段就停在该阶段。

需要自然语言触发端到端开发时，可在可信项目指令或 Bot Soul 里写明适用条件，例如

> 用户要求把新功能从设计做到实现验收时，调用 `spec-driven-dev --auto`。
> 只读咨询、单阶段工作和小修复沿用各自流程。

未配置时需显式要求执行。[自动推进](skills/spec-driven-dev/SKILL.md#入口路由) 不授予派工、
上传、推送或部署权限。默认复用已有规格、测试和验收样例，不为流程补建文档或重写测试。
明确要求独立审查时，缺少授权或执行条件就报告阻塞。

`--strict`、明确的整套审计要求或已有正式检查点进入[正式编排](skills/spec-driven-dev/SKILL.md#编排契约)。
请同时安装所用的阶段技能、`code-review` 和 `validation`。Strict 还需获准使用 `multi-agent-loop` 做独立审查。
[交付规则](skills/spec-driven-dev/guides/delivery.md)说明第 10 步如何核对版本、处理缺证与恢复返工。

从 `spec-driven-dev` 7 开始，正式交付检查的第 4 个参数是来自可信观察者的独立记录索引。
缺少索引的旧调用保留诊断能力，结论为 UNKNOWN。报告里的路径、文字或退出码不能独立证明验收成功。
升级前按[记录格式](skills/spec-driven-dev/guides/delivery.md#记录与运行)核对来源和同一版本的失败记录。

[multi-agent-loop](skills/multi-agent-loop/references/run.md) 4 使用新的只读任务模板，最多三轮。
历史任务保留原记录。新任务按新模板生成，不能用重命名或参数跳过审查。
内容委派和独立审查分别核对授权。要求只能读取指定目录时，须用外层隔离并验证边界。
[本地预览](skills/brainstorming/visual-companion.md)默认仅本机可见。
新版本停止脚本要求当前会话回执，升级前先正常结束旧预览。

[figma-export](skills/figma-export/SKILL.md) 仅处理本次选中并成功下载的资源。
只导出时调用 `export.sh` 的前三个参数。第四个参数会启用外部压缩，只有获准向
[Tinify](skills/tinify/SKILL.md) 传送对应图片时才提供。两者均由脚本在本机读取所需密钥。

### 冲突处理

- `--force` 覆盖已有目录
- `--merge` 合并并覆盖同名文件
- 不加参数会交互式选择（覆盖 / 合并 / 取消）

### 卸载

- `-r, --remove <skillName>` 按名称移除已安装的技能目录

### 从 Git 仓库安装

- 支持 GitHub URL 或 `owner/repo` 简写
- 仓库内非根目录的 Skill 用 `--subdir` 指定
- 可用 `--ref` 指定分支或 tag
- 需要本机已安装 `git`

## 安装位置

### 全局（不传 `destination_project_path`）

- Codex: `$CODEX_HOME/skills`（默认 `~/.codex/skills`）
- Claude Code: `~/.claude/skills`
- Gemini CLI: `~/.gemini/skills`

### 项目级（传 `destination_project_path`）

- Codex: `{project}/.codex/skills`
- Claude Code: `{project}/.claude/skills`
- Gemini CLI: `{project}/.gemini/skills`

## SKILL.md 要求

- 必须包含 YAML frontmatter
- 必填字段：`name`、`description`

示例：

```md
---
name: code-reviewer
description: Reviews code using team standards.
---

# Code Reviewer

...
```
