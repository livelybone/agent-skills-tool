---
name: spec-driven-dev
description: 规范驱动开发编排器。仅在用户明确要求执行 spec-driven-dev，或将 `--auto` / `--strict` 作为执行指令时触发；讨论、解释、诊断、比较或仅提及名称不触发。
metadata:
  version: 4.3.0
  tags:
    - ai-workflow
    - spec-driven
    - orchestration
    - modeling
    - epic-planning
    - development-process
---

# Spec Driven Dev

## What

`spec-driven-dev` 是规范驱动开发的顶层 controller。它把开发需求编排成一条可续接、可审查、可验证的阶段链路：澄清、建模、规格、测试、实现、审查和总结。

它不生产各阶段的详细内容。内容由对应 worker skill 负责，controller 只维护路由、gate、checkpoint、review decision 和 workflow summary。

## Why

本流程解决的核心问题是：不要从模糊需求直接跳到实现，也不要让实现反向定义规格和测试。

它保证：

- 需求不清时先澄清
- 新领域信息先建模
- 规格先于测试，测试先于实现
- 内容产物先审查，再进入下一阶段
- 中断后能从 `WorkflowCheckpoint` 恢复

## How

1. 确立三个正交维度：Scope（Single / Epic）、Interaction（Standard / Auto）与 Assurance（Adaptive / Strict）。
2. 在 Intake 阶段确认本次 workflow 是否允许使用 subagent 执行内容阶段 worker、是否允许使用跨 agent runner 执行 Review，并写入 checkpoint。
3. 独立评估 Complexity 与 Risk；两者的职责边界见 `guides/complexity.md` 与 `guides/risk.md`。
4. 按 `guides/reuse.md` 检查已有阶段是否可复用，只重新执行 stale 阶段。
5. Controller 按需澄清；复杂澄清在用户输入齐后可委派 `requirements-clarification`。
6. 调用 `modeling-first`，或走已批准的 modeling exemption。
7. 为内容阶段写 `StageHandoff`；若 `Worker Execution Policy = subagent-allowed`，通过宿主 subagent / Task 启动对应 Stage Worker，否则只在 workflow 明确允许 inline 时由 Controller 执行。
8. 收集 `StageResult`，更新 `WorkflowCheckpoint` 和 `DecisionLog`。
9. 对完成或复用的内容阶段执行、复用或记录 Review Decision。
10. gate 通过后进入下一阶段；最终运行机械校验并输出 summary。

## 架构设计

`SKILL.md` 是流程本体；其它文件只补充本文件中的某个模式、阶段、产物或校验，不重新定义主流程。

| 层 | 负责 | 文件 |
|----|------|------|
| Controller | 入口路由、stage gate、checkpoint、review decision、summary | `SKILL.md` |
| Mode Workflow | Standard / Auto / Epic 的模式差异 | `workflows/*.md` |
| Guide | 横切规则与阶段执行补充 | `guides/*.md` |
| Worker Skill | 内容阶段的语义、模板和质量门槛 | 相邻 worker skill |
| Review Prompt | 阶段审查清单和输出要求 | `prompts/*.md` |
| Template | 编排产物字段格式 | `templates/*.md` |
| Script | 可机械验证的 gate | `scripts/*.sh` |

负向边界：`prompts/` 不决定是否启动 Review 或推进下一阶段；`templates/` 不定义流程语义或 worker 内容语义；`scripts/` 不替代 controller judgment 或 worker 规则。

核心边界：`multi-agent-loop` 只用于 Review，不用于内容阶段生产。

## 角色描述

| 角色 | 负责 | 不负责 |
|------|------|--------|
| Controller / Orchestrator | 路由入口、写 handoff、启动 worker/reviewer、裁决 gate、更新 checkpoint、输出 summary | 不生产 worker 内容产物，不吞掉 Review judgment |
| Stage Worker | 作为宿主 subagent / Task 加载目标 worker skill，消费 `StageHandoff`，生产正式 artifact 和 `StageResult` | 不直接与用户交互，不决定 workflow 是否进入下一阶段，不改写流程 gate |
| Reviewer | 按 `guides/review.md` 和对应 `prompts/*-review.md`，通过 `multi-agent-loop` 独立审查已产出 artifact，输出 findings | 不直接修复，不裁决 findings 是否成立，不推进流程 |

## 工作流程

### 入口路由

只有以下输入会启动新 workflow：

- 用户明确要求“执行 / 运行 / 按 `spec-driven-dev` 开发”。
- 用户把 `--auto` 或 `--strict` 作为本次开发流程的执行指令。
- 用户明确要求“完整规范驱动流程”，此时同时选择 `Assurance = strict`。

询问、解释、诊断、评审或比较 `spec-driven-dev` 本身不启动 workflow；仅提及
`spec-driven-dev`、`--auto`、`spec`、`plan` 或 `epic` 也不启动。用户说“继续”时，若存在
同一 Requirement Baseline 的 checkpoint，只按 `guides/reuse.md` 恢复；不得重新 Intake、
建模或创建新 run。

Controller 在 Intake 阶段必须确立两项执行权限，并写入 `WorkflowCheckpoint`：

- `Worker Execution Policy`：`subagent-allowed` 或 `controller-only`。前者允许 Controller 通过宿主 subagent / Task 启动内容阶段 worker；后者禁止启动内容阶段 subagent，Controller 只能在对应 workflow 明确允许 inline 的场景内执行，否则必须停为 `blocked:<reason>` 或升级给用户。
- `Review Runner Policy`：`cross-agent-allowed` 或 `manual-only`。前者允许 Review stage
  通过 `multi-agent-loop` 启动跨 agent runner；后者禁止跨 agent Review runner。只有
  Assurance = Adaptive 且符合 Complexity × Risk 规则时才可记录合法 skip。

Standard 模式下，Controller 必须询问用户这两项权限；用户未明确回答时分别按
`controller-only` 和 `manual-only` 处理。Auto + Strict 推荐 subagent worker 与 cross-agent
review runner；Auto + Adaptive 按阶段派生 recommendation，不做全局推荐。推荐不等于
授权。只有当前用户消息或项目级 `AGENTS.md` 明确授权 subagent / delegation /
parallel agent work / cross-agent review 时，Controller 才能写入 `subagent-allowed` /
`cross-agent-allowed`。缺少权限时仅在当前内容阶段或 Review 被 Complexity、Risk、
Assurance 规则强制要求对应执行器时阻塞；不得把缺少权限当成合法跳过理由。

| 条件 | 路由 |
|------|------|
| 指定 `--auto` | Interaction = Auto：自动推进，遇升级边界才暂停；不改变审查强度 |
| 未指定 `--auto` | Interaction = Standard：关键 gate 等待人工确认 |
| 明确指定 `--strict` / “严格完整流程” | Assurance = Strict：每个 Review 都执行 |
| 未指定严格流程 | Assurance = Adaptive：按 Complexity × Risk 决定 Review |
| 跨多个模块或需要模块契约 | Scope = Epic：先建模再 plan |
| 缺少 goal / actors / trigger / scope / acceptance signals | 先澄清 |
| 输入明确且单模块可承载 | Scope = Single，直接建模 |

Scope 与 Risk 必须从需求事实派生，不作为调用方随意选择的配置。Risk 不确定时按 High
处理；Risk 信号和证据格式见 `guides/risk.md`。

### Stage Registry

方括号标注该步骤的 primary executor。多角色步骤不把所有角色塞进标题；协作角色写在下一行。Controller 始终拥有 gate 裁决权。

| Step No. | Stage key | Stage name | Primary role | Executor / skill | StageResult key | Review result key | Review prompt |
|----------|-----------|------------|--------------|------------------|-----------------|-------------------|---------------|
| 1 | `intake` | `[Controller]: Intake And Route` | Controller | N/A | N/A | N/A | N/A |
| 2 | `clarification` | `[Controller]: Clarify If Needed` | Controller | optional `requirements-clarification` | `<module>/clarification` | N/A | N/A |
| 3 | `modeling` | `[Stage Worker]: Modeling` | Stage Worker | `modeling-first` | `<module>/modeling` | `<module>/modeling` | `prompts/upstream-review.md` or `prompts/exemption-review.md` |
| 4 | `modeling-review` / `exemption-review` | `[Reviewer]: Modeling Review / Modeling Exemption Review` | Reviewer | `multi-agent-loop` | N/A | same as reviewed content key | see Step 3 |
| 5 | `plan` | `[Controller]: Plan If Epic` | Controller | N/A | `_workflow/plan` | `_workflow/plan` | `prompts/plan-review.md` |
| 6 | `plan-review` | `[Reviewer]: Plan Review` | Reviewer | `multi-agent-loop` | N/A | `_workflow/plan` | `prompts/plan-review.md` |
| 7 | `tech-spec` | `[Stage Worker]: Tech Spec` | Stage Worker | `tech-spec-writing` | `<module>/tech-spec` | `<module>/tech-spec` | `prompts/spec-review.md` |
| 8 | `spec-review` | `[Reviewer]: Spec Review` | Reviewer | `multi-agent-loop` | N/A | same as reviewed content key | `prompts/spec-review.md` |
| 9 | `test-design-and-implementation` | `[Stage Worker]: Test Design And Implementation` | Stage Worker | `test-design-and-implementation` | `<module>/test-design-and-implementation` | `<module>/test-design-and-implementation` | `prompts/test-review.md` |
| 10 | `test-review` | `[Reviewer]: Test Review` | Reviewer | `multi-agent-loop` | N/A | same as reviewed content key | `prompts/test-review.md` |
| 11 | `feature-implementation` | `[Stage Worker]: Feature Implementation` | Stage Worker | `feature-implementation-from-spec` | `<module>/feature-implementation` | `<module>/feature-implementation` | `prompts/impl-review.md` |
| 12 | `impl-review` | `[Reviewer]: Implementation Review` | Reviewer | `multi-agent-loop` | N/A | same as reviewed content key | `prompts/impl-review.md` |
| 13 | `verification` / `epic-summary` | `[Controller]: Workflow Verification And Summary` | Controller | N/A | N/A | N/A | N/A |

非 Epic 场景跳过 `plan` / `plan-review`。Epic 在 Plan 之后按模块重复步骤 7-12。Review stage 执行细节见 `guides/review.md`。

`<module>` 在 Epic 模块步骤使用 plan 模块名，Epic 级步骤使用 `_workflow`，非 Epic 固定为 `single`。`Stage Results` 与 `Review Results` 必须使用同一个被审查内容 key 配对，例如 `payment/tech-spec`；Review stage 自身不创建 `StageResult`。

### 编排契约

| Artifact | 是否落盘 | 默认路径规则 |
|----------|----------|--------------|
| `StageHandoff` | 是；内容阶段需要，Review stage 不使用 | `.spec-driven-dev/<run>/<module>/<stage-key>/handoff.md` |
| `StageResult` | 是；内容阶段和 Epic Plan 需要 | `.spec-driven-dev/<run>/<module>/<stage-key>/stage-result.md` |
| `WorkflowCheckpoint` | 是；每个阶段完成后必须更新 | `.spec-driven-dev/<run>/<module>/checkpoint.md` |
| `DecisionLog` | 是；追加写入日志文件，不是每条一个文件 | `.spec-driven-dev/<run>/<module>/decision-log.md` |

`<run>` 在 Epic 场景使用 Epic name，非 Epic 固定为 `single`。`<module>` 与 `<stage-key>` 按 Stage Registry 取值。`Stage Results`、`Review Results`、`Artifact Index` 与 `DecisionLog.当前阶段` 的索引 key 统一写成 `<module>/<stage-key>`。

Review artifact 仍由 `multi-agent-loop` 写入 `.agent-loop/<task-name>/r<N>/agent-output.md` 和 `agent-judgment.md`；`.spec-driven-dev` 只在 checkpoint / decision log 中登记 review result 路径和 controller judgment 摘要。若用户或项目选择不同路径，Controller 必须在首次 `DecisionLog` 和 `WorkflowCheckpoint.Context Summary` 中记录实际路径。后续所有 checkpoint 索引以实际路径为准。

首次创建 `.spec-driven-dev/<run>/` 之前，Controller 必须运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/ensure-workdir-exclude.sh [workdir]`，把 `.spec-driven-dev/` 写入 `<workdir>/.git/info/exclude`（per-clone 级，不修改团队 .gitignore；幂等，多次调用安全），避免编排产物污染项目工作树。对应 multi-agent-loop 的 `.agent-loop/` exclude 处理。

进入下一内容阶段前，上一内容阶段必须有正式 artifact、`StageResult.Status = done`、Review Decision 和已落盘 checkpoint。

已有内容阶段可按 `guides/reuse.md` 复用。复用不伪造新的 `StageResult`：保留原
Stage Results / Review Results 路径，在 `WorkflowCheckpoint.Reuse Decisions` 和
Decision Log 中记录输入签名、复用结论与证据。任一上游输入变化会使受影响的下游阶段
stale；最终机械校验不因复用而跳过。

### 审查契约

- `executed:<review-result-path>`：按 `guides/review.md` 启动 `multi-agent-loop`，加载对应 review prompt，并完成 controller judgment。
- `skipped:<complexity + risk + reason>`：仅 Assurance = Adaptive 且符合
  `guides/complexity.md` 与 `guides/risk.md` 时允许。Interaction = Auto / Standard
  不改变能否跳过；`Review Runner Policy = manual-only` 不是独立跳过理由。

Assurance = Strict 时 Review Decision 只能是 `executed`。Assurance = Adaptive 时，
High Risk 模块的 Test Review 与 Implementation Review 也只能是 `executed`；Spec Review
和 Modeling Review 仍按 Complexity 判断。Clarification 阶段不设独立 Review。Review
轮次完全由 `multi-agent-loop` 的收敛协议控制，本 skill 不复制轮次规则。

非法状态：`StageResult.Status = done` 后，`Next Action` 不得直接指向下一 content worker；必须先完成 Review Decision 并更新 `WorkflowCheckpoint.Review Results`。

### 不可跳过校验

- 引用建模单元时运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh`。
- Epic plan 运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-plan-structure.sh`，并执行 Plan Review。
- Workflow Verification 完成前运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-review-results.sh` 校验 `WorkflowCheckpoint.Stage Results` / `Review Results` 配对。
- 走 modeling exemption 时执行 Modeling Exemption Review。
- High Risk 模块必须执行 Test Review 与 Implementation Review。
- 复用阶段仍必须通过最终机械校验；输入签名不匹配时不得复用。

### 补充文件

- Standard：`workflows/standard.md`
- Auto：`workflows/auto.md`
- Epic：`workflows/epic.md`
- Review stage execution：`guides/review.md`

### 完成定义

workflow 完成意味着：澄清已按需完成，建模或豁免已就绪，规格/测试/实现按序完成或被
有效复用，每个内容阶段都有 `StageHandoff`、`StageResult` 和合法 Review Decision，
checkpoint 与机械校验通过，最终状态可由 `DeliveredChange` 和 summary 说明。

## 引用资料

路径相对 skill 安装目录，即包含本 `SKILL.md` 的目录。

脚本与模板随 skill 一起分发，运行时直接从 skill 目录调用；不需要复制到目标项目仓库。目标项目里没有这些脚本不是合法跳过理由。命令示例中的 `$SPEC_DRIVEN_DEV_SKILL_DIR` 指本 skill 安装目录的绝对路径。

- `workflows/*.md` — Standard / Auto / Epic 模式补充
- `guides/complexity.md` — 复杂度分级与 Adaptive Review 触发
- `guides/risk.md` — 独立风险分级与 High Risk 强制 Review
- `guides/reuse.md` — 阶段输入签名、复用与失效传播
- `guides/review.md` — Review stage 执行
- `guides/upstream-ref.md` / `guides/upstream-coverage.md` — 上游追溯规则
- `prompts/*.md` — 各阶段 Review prompt
- `templates/*.md` — 编排产物模板
- `scripts/*.sh` — 机械校验脚本（`check-*.sh`）+ 工作目录初始化（`ensure-workdir-exclude.sh`）
