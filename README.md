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

单独安装 [spec-driven-dev](skills/spec-driven-dev/SKILL.md) 时，第 10 步还需要同级的
[code-review](skills/code-review/SKILL.md) 和 [validation](skills/validation/SKILL.md)。
两者也可独立做代码评审与业务验收。[交付规则](skills/spec-driven-dev/guides/delivery.md)
说明了如何核对版本、处理缺证和恢复返工。只有可选的重复扫描依赖本地 jscpd 4 或 5。

### 按任务选用技能

[using-superpowers](skills/using-superpowers/SKILL.md) 列出了常见交付目标和对应入口。
安装器负责复制文件。是否选中技能取决于客户端实际加载的版本、用户请求和项目指令。
单独诊断用 [debugging](skills/debugging/SKILL.md)，审改动用 [code-review](skills/code-review/SKILL.md)，
验收用户结果用 [validation](skills/validation/SKILL.md)。只要一个阶段就停在该阶段。

需要自然语言触发完整开发时，可在可信项目指令或 Bot Soul 里写明适用条件，例如

> 用户要求把新功能从设计做到实现验收时，调用 `spec-driven-dev --auto`。
> 只读咨询、单阶段工作和小修复沿用各自流程。

未配置时需显式要求执行。[自动推进](skills/spec-driven-dev/SKILL.md#入口路由) 不授予派工、
上传、推送或部署权限。需要独立执行者却缺少许可时会按审查规则降档或报告阻塞。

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
