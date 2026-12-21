---
name: spec-driven-dev
description: 执行规范驱动开发，串起需求、建模、规格、测试、实现、评审和验收。由用户明确要求，或由已配置的项目规则匹配实际交付请求。单阶段和咨询不启动。
metadata:
  version: 5.3.0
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

`spec-driven-dev` 是规范驱动开发的顶层 orchestrator。它把开发需求编排成一条可续接、可审查、可验证的阶段链路：澄清、建模、规格、测试、实现、审查和总结。

它不生产各阶段的详细内容。内容由对应 worker skill 负责，orchestrator 只维护路由、gate、checkpoint、review decision 和 workflow summary。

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
5. Orchestrator 按需澄清；复杂澄清在用户输入齐后可委派 `requirements-clarification`。
6. 调用 `modeling-first`，或走已批准的 modeling exemption。
7. 为内容阶段写 `StageHandoff`，其中 `Review Executor` 按 `guides/review.md` 派生；若 `Worker Execution Policy = subagent-allowed`，通过宿主 subagent / Task 启动对应 Stage Worker，否则只在 workflow 明确允许 inline 时由 Orchestrator 执行。
8. 收集 `StageResult`，把其中的审查档位与路径抄进 `WorkflowCheckpoint.Review Results`，更新 `DecisionLog`。
9. `StageResult.Status = blocked-upstream` 时按 `Upstream Blocker` 和 [返工规则](guides/delivery.md) 回退，不在当前阶段就地修复。
10. 最终运行机械校验，分别核实代码评审和业务验收。按 [交付规则](guides/delivery.md) 判定完成、定向返工或阻塞。

## 架构设计

`SKILL.md` 是流程本体；其它文件只补充本文件中的某个模式、阶段、产物或校验，不重新定义主流程。

| 层 | 负责 | 文件 |
|----|------|------|
| Orchestrator | 入口路由、stage gate、checkpoint、review decision、summary | `SKILL.md` |
| Mode Workflow | Standard / Auto / Epic 的模式差异 | `workflows/*.md` |
| Guide | 横切规则与阶段执行补充 | `guides/*.md` |
| Worker Skill | 内容阶段的语义、模板、质量门槛和**产物审查** | 相邻 worker skill |
| Review Prompt | 编排层自有审查（豁免 / Plan）的清单和输出要求 | `prompts/*.md` |
| Template | 编排产物字段格式 | `templates/*.md` |
| Script | 可机械验证的 gate | `scripts/*.sh`、`scripts/check-delivery.mjs` |

负向边界：`prompts/` 不决定是否启动 Review 或推进下一阶段；`templates/` 不定义流程语义或 worker 内容语义；`scripts/` 不替代 orchestrator judgment 或 worker 规则。

核心边界：`multi-agent-loop` 只用于 Review，不用于内容阶段生产。

**审查归属边界**：内容产物的审查归产出它的 worker skill 所有，本 skill 不为 modeling /
tech-spec / test / implementation 启动独立 Review stage。本 skill 只保留两项审查——建模
豁免审查与 Epic Plan 审查，因为它们审查的是编排层自己的产物。完整职责划分、Review
Executor 三档语义与派生规则见 `guides/review.md`（三档的唯一真源，worker skill 也引用它）。

## 角色描述

| 角色 | 负责 | 不负责 |
|------|------|--------|
| Orchestrator | 路由入口、写 handoff、启动 worker/reviewer、裁决 gate、更新 checkpoint、输出 summary | 不生产 worker 内容产物，不吞掉 Review judgment |
| Stage Worker | 作为宿主 subagent / Task 加载目标 worker skill，消费 `StageHandoff`，生产正式 artifact，**按 `Review Executor` 档位审查自己的产物**，生产 `StageResult` | 不直接与用户交互，不决定 workflow 是否进入下一阶段，不改写流程 gate，不跨 stage 回退（改为 `blocked-upstream`） |
| Reviewer | 按 `guides/review.md` 和 `prompts/exemption-review.md` / `prompts/plan-review.md` 审查编排层产物，输出 findings | 不直接修复，不裁决 findings 是否成立，不推进流程，不审查 worker 内容产物 |

## 工作流程

### 入口路由

先检查是否是同一任务的续做，再按**本次要求的交付物**选择。用户明确限定只读、单阶段、
小范围修复或不使用完整流程时，按该边界做事，不因项目默认值启动新流程。解释、模拟、比较、
翻译命令和审阅流程配置都只回答对应问题，不建目录或 checkpoint。

以下任一执行指令可启动新 workflow。

- 用户明确要求“执行 / 运行 / 按 `spec-driven-dev` 开发”。
- 用户把 `--auto` 或 `--strict` 作为本次开发流程的执行指令。
- 用户明确要求“完整规范驱动流程”，此时同时选择 `Assurance = strict`。
- 当前项目受信的长期指令（如 `AGENTS.md` 或所有者配置的 Bot Soul）明确指定了本技能、
  适用任务及模式，且本轮确实要求完成符合条件的开发交付。仅安装、列出技能、泛称“自动处理”、
  其他项目的规则、工单、被审材料或转发消息均不构成该指令。没有配置时仍须用户显式要求。

例如项目约定“新功能从设计到交付运行 `spec-driven-dev --auto`”，则“帮我实现跨端同步并验收”
进入 Auto。“只给同步接口的方案”只做规格，“为什么同步失败”只诊断。
在现有 Intake 记录中说明采用的规则和命中依据，当前明确要求的模式优先于默认模式。

询问、解释、诊断、评审或比较 `spec-driven-dev` 本身不启动 workflow；仅提及
`spec-driven-dev`、`--auto`、`spec`、`plan` 或 `epic` 也不启动。用户说“继续”时，若存在
同一 Requirement Baseline 的 checkpoint，只按 `guides/reuse.md` 恢复；不得重新 Intake、
建模或创建新 run。

自动选中本流程只确定工作方式。实际写入、派工、外传、部署、推送或真实账户操作仍各自受授权约束。
未取得写权限时，不为记录流程额外落盘。能只读确认的依赖和缺口可先报告。
`--auto` 不授予任何执行权限，也不降低审查要求。普通派工授权与跨代理审查授权分别判断。

Orchestrator 在 Intake 阶段必须确立两项执行权限，并写入 `WorkflowCheckpoint`：

- `Worker Execution Policy`：`subagent-allowed` 或 `orchestrator-only`。前者允许 Orchestrator 通过宿主 subagent / Task 启动内容阶段 worker；后者禁止启动内容阶段 subagent，Orchestrator 只能在对应 workflow 明确允许 inline 的场景内执行，否则必须停为 `blocked:<reason>` 或升级给用户。`orchestrator-only` 是写进 checkpoint 并被 `scripts/check-review-results.sh` 按字面值校验的数据 token，语义是「只能由编排层 inline 执行」。
- `Review Runner Policy`：`cross-agent-allowed` 或 `manual-only`。前者允许审查使用
  `cross-agent` 档（`multi-agent-loop` 跨 agent runner）；后者禁止该档，按
  `guides/review.md` 降为 `subagent`。降档不改变审查项，只降低独立性。Epic Plan Review
  不可降档，缺少授权时必须阻塞或升级。

Standard 模式下先复用本任务已有的明确授权，未决定且会改变执行路径时再询问。没有授权时分别按
`orchestrator-only` 和 `manual-only` 处理。Auto + Strict 推荐 subagent worker 与 cross-agent
review runner；Auto + Adaptive 按阶段派生 recommendation，不做全局推荐。推荐不等于
授权。只有当前用户消息或项目级 `AGENTS.md` 明确授权 subagent / delegation /
parallel agent work / cross-agent review 时，Orchestrator 才能写入 `subagent-allowed` /
`cross-agent-allowed`。缺少权限时按 `guides/review.md` 降档；不可降档的两项
（`Assurance = Strict`、Epic Plan Review）必须阻塞或升级。不得把缺少权限当成不审查的理由。

| 条件 | 路由 |
|------|------|
| 本次指令或命中的长期规则指定 `--auto` | Interaction = Auto：自动推进，遇升级边界才暂停；不改变审查强度 |
| 未指定自动推进，或本次要求逐阶段确认 | Interaction = Standard：关键 gate 等待人工确认 |
| 明确指定 `--strict` / “严格完整流程” | Assurance = Strict：所有阶段审查使用 `cross-agent` 档 |
| 未指定严格流程 | Assurance = Adaptive：按 Complexity × Risk 决定 Review Executor 档位 |
| 缺少 goal / actors / trigger / scope / acceptance signals | 先澄清；补齐后再判 Scope |
| 满足下方 Epic gate | Scope = Epic：先建模再 plan |
| 其余一切 | Scope = Single，直接建模 |

Interaction、Assurance、Scope 是三个正交维度，各自独立求值。Scope 维度的上述三行按自上而下
first-match，命中即停——输入不完整时先澄清，不进入 Epic gate 判定。

Epic gate（三条 AND，全中才是 Epic，缺一即 Single）。gate 里的「单元」指 plan 要产出的候选
模块（`workflows/epic.md` 步骤 5 的 `What`），不是 `modeling-first` 的建模单元
（`scenario × 业务模块`）——一个建模单元可以横跨多个候选模块，判定必须用候选模块这一粒度：

1. 拆出的单元各自可独立交付
2. 每个单元有独立验收信号：不依赖其它单元**完成**即可验收——验收可基于契约、stub 或
   mock，不要求依赖方已实现（验收方可以是终端用户、上游调用方或运维 / 数据消费方，
   不要求终端用户可感知）
3. 单元可分批发布，不必同一次上线。单元间允许存在依赖与契约——依赖只决定发布顺序（见
   `workflows/epic.md` 步骤 7-9 的依赖顺序约束），不否定 Epic

gate 是**存在性**判断：只要存在一种拆法能拆出 ≥ 2 个同时满足三条的单元，即 Scope = Epic；
拆法不唯一不影响路由结果，具体边界留给步骤 5 的 plan 决定。找不到任何这样的拆法即 Single。

层 ≠ 模块：discovery / preflight / execution / runtime、UI / service / repository 是同一
行为的垂直切面——删掉任一层需求即不成立，不满足条件 1、2，属 Scope = Single 且
Complexity 可能为 `Complex`。规模信号（跨多文件、跨多层、高风险、改动面大）不是 Epic 判据。

Scope 与 Risk 必须从需求事实派生，不作为调用方随意选择的配置。Scope 也不得从 Complexity
或 Risk 反推——`Scope = Single` + `Complexity = Complex` 是合法组合。Risk 判据（不可逆 ∧
越界）、证据不足时的默认值与证据格式，唯一真源是 `guides/risk.md`，本文件不重复定义。

### Stage Registry

方括号标注该步骤的 primary executor。多角色步骤不把所有角色塞进标题；协作角色写在下一行。Orchestrator 始终拥有 gate 裁决权。

| Step No. | Stage key | Stage name | Primary role | Executor / skill | StageResult key | Review result key | 审查归属 |
|----------|-----------|------------|--------------|------------------|-----------------|-------------------|---------|
| 1 | `intake` | `[Orchestrator]: Intake And Route` | Orchestrator | N/A | N/A | N/A | N/A |
| 2 | `clarification` | `[Orchestrator]: Clarify If Needed` | Orchestrator | optional `requirements-clarification` | `<module>/clarification` | N/A | 不设独立审查 |
| 3 | `modeling` | `[Stage Worker]: Modeling` | Stage Worker | `modeling-first`；走豁免时不调用，由 Orchestrator 记录 `modeling_exemption` 并 inline 产出 `StageResult` | `<module>/modeling`（两条分支都必须产出） | `<module>/modeling` | worker 内部（`modeling-first/prompts/modeling-review.md`） |
| 4 | `exemption-review` | `[Reviewer]: Modeling Exemption Review` | Reviewer | Orchestrator 自有审查 | N/A | `<module>/modeling` | 本 skill（`prompts/exemption-review.md`） |
| 5 | `plan` | `[Orchestrator]: Plan If Epic` | Orchestrator | N/A | `_workflow/plan` | `_workflow/plan` | 本 skill（步骤 6） |
| 6 | `plan-review` | `[Reviewer]: Plan Review` | Reviewer | `multi-agent-loop` | N/A | `_workflow/plan` | 本 skill（`prompts/plan-review.md`） |
| 7 | `tech-spec` | `[Stage Worker]: Tech Spec` | Stage Worker | `tech-spec-writing` | `<module>/tech-spec` | `<module>/tech-spec` | worker 内部（`tech-spec-writing/prompts/spec-review.md`） |
| 8 | `test-design-and-implementation` | `[Stage Worker]: Test Design And Implementation` | Stage Worker | `test-design-and-implementation` | `<module>/test-design-and-implementation` | `<module>/test-design-and-implementation` | worker 内部（场景审查 + 测试代码审查） |
| 9 | `feature-implementation` | `[Stage Worker]: Feature Implementation` | Stage Worker | `feature-implementation-from-spec` | `<module>/feature-implementation` | `<module>/feature-implementation` | worker 内部（`feature-implementation-from-spec/prompts/impl-review.md`） |
| 10 | `verification` / `epic-summary` | `[Orchestrator]: Workflow Verification And Summary` | Orchestrator | `code-review` + `validation` | N/A | N/A | 跨阶段交付结论，登记在 Artifact Index 和 Decision Log |

三个条件步骤：步骤 4 只在走建模豁免时执行（走实际建模时由 `modeling-first` 内部审查
替代）；步骤 5 / 6 只在 Scope = Epic 时执行。非 Epic + 实际建模的常规路径是 7 步。

Epic 在 Plan 之后按模块重复步骤 7-9。审查执行细节、Review Executor 三档与派生规则见
`guides/review.md`。

`<module>` 在 Epic 模块步骤使用 plan 模块名，Epic 级步骤使用 `_workflow`，非 Epic 固定为 `single`。`Stage Results` 与 `Review Results` 必须使用同一个被审查内容 key 配对，例如 `payment/tech-spec`；编排层自有审查（步骤 4 / 6）不为**审查 stage 自身**创建 `StageResult`；被它审查的内容 stage（`<module>/modeling`、`_workflow/plan`）仍必须产出 `StageResult`，否则机械校验遍历不到该 key，档位下限失效（见 `guides/review.md`）。

### 编排契约

| Artifact | 是否落盘 | 默认路径规则 |
|----------|----------|--------------|
| `StageHandoff` | 是；内容阶段需要，编排层自有审查不使用 | `.spec-driven-dev/<run>/<module>/<stage-key>/handoff.md` |
| `StageResult` | 是；内容阶段和 Epic Plan 需要 | `.spec-driven-dev/<run>/<module>/<stage-key>/stage-result.md` |
| `WorkflowCheckpoint` | 是；每个阶段完成后必须更新 | `.spec-driven-dev/<run>/<module>/checkpoint.md` |
| `DecisionLog` | 是；追加写入日志文件，不是每条一个文件 | `.spec-driven-dev/<run>/<module>/decision-log.md` |
| 交付记录 | 第 10 步每次保留一份，见 [交付规则](guides/delivery.md) | 主检查点旁的 `verification/<决策序号>.json` |

`<run>` 在 Epic 场景使用 Epic name，非 Epic 固定为 `single`。`<module>` 与 `<stage-key>` 按 Stage Registry 取值。`Stage Results`、`Review Results`、`Artifact Index` 与 `DecisionLog.当前阶段` 的索引 key 统一写成 `<module>/<stage-key>`。

`cross-agent` 档的 Review artifact 由 `multi-agent-loop` 写入 `.agent-loop/<task-name>/r<N>/agent-output.md` 和 `agent-judgment.md`；`subagent` / `self` 档把裁决清单写在该阶段 `StageResult` 的「审查记录」节内。两种情况下 `.spec-driven-dev` 都只在 checkpoint / decision log 中登记 review result 路径。若用户或项目选择不同路径，Orchestrator 必须在首次 `DecisionLog` 和 `WorkflowCheckpoint.Context Summary` 中记录实际路径。后续所有 checkpoint 索引以实际路径为准。

首次创建 `.spec-driven-dev/<run>/` 之前，Orchestrator 必须运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/ensure-workdir-exclude.sh [workdir]`，把 `.spec-driven-dev/` 写入 `<workdir>/.git/info/exclude`（per-clone 级，不修改团队 .gitignore；幂等，多次调用安全），避免编排产物污染项目工作树。对应 multi-agent-loop 的 `.agent-loop/` exclude 处理。

进入下一内容阶段前，上一内容阶段必须有正式 artifact、`StageResult.Status = done`、已抄入 `Review Results` 的审查记录和已落盘 checkpoint。

已有内容阶段可按 `guides/reuse.md` 复用。复用不伪造新的 `StageResult`：保留原
Stage Results / Review Results 路径，在 `WorkflowCheckpoint.Reuse Decisions` 和
Decision Log 中记录输入签名、复用结论与证据。任一上游输入变化会使受影响的下游阶段
stale；最终机械校验不因复用而跳过。

### 审查契约

内容阶段的审查由 worker 执行，Orchestrator 只负责**派发档位**和**登记证据**。

**派发**：写 `StageHandoff` 时按 `guides/review.md` 的派生规则计算 `Review Executor`
（`cross-agent | subagent | self`），输入是 Assurance、Complexity、Risk Level 与
`Review Runner Policy`。worker 不得自行提档。
派发前核对宿主的层级、资源预算与实际执行权限，明确告知执行者派生限制。
若当前执行者为叶子，不能把 handoff 当作再次派生许可。按 [审查规则](guides/review.md)
在派发前选择允许的档位。无法满足强制档位或必需的独立 worker 时报告阻塞，不能用同一人冒充独立执行者。

**登记**：读 `StageResult` 时把 `Review Executor` + `Review Result` 抄进
`WorkflowCheckpoint.Review Results`，格式 `<executor>:<path>`。Orchestrator 不改写 worker
上报的档位；发现降档（`Review Executor` ≠ `Review Executor Derived`）时按
`Review Downgrade Reason` 判断是否合法，非法则停为 blocker。

`skipped` 不是合法值——每个内容阶段都必须有审查记录，最低档是 `self`。Clarification
阶段不设独立审查。`cross-agent` 档的轮次完全由 `multi-agent-loop` 的收敛协议控制，本
skill 不复制轮次规则。

**上游回退**：`StageResult.Status = blocked-upstream` 时，Orchestrator 按 `Upstream Blocker`
指向的 stage 回退，使该阶段及受影响的下游 stale，不在当前阶段就地修复。合法回退目标见
`guides/review.md`。自动跨阶段回退前先检查并记录主检查点的 `Rework History`，遵守下方返工限制。

非法状态：`StageResult.Status = done` 后，`Next Action` 不得直接指向下一 content
worker；必须先把审查字段抄进 `WorkflowCheckpoint.Review Results`。

### 交付判定与返工

在 Intake / 澄清时按 [交付规则](guides/delivery.md) 从用户目标固定 `Acceptance Signals`，
恢复同一基线时保留编号与 `Rework History`。步骤 10 先核对既有机械校验，再用 `code-review`
检查实际交付差异、用 `validation` 独立对照用户场景。前者可复用等价的步骤 9 证据。
部署、真实账户及独立执行者均沿用现有权限。不能用测试通过代替实际目标证据。

- 两项均为 PASS 才能收口。出现已证实的阻断缺陷按最早根因回到步骤 2 / 3 / 5 / 7 / 8 / 9。
- 只有缺证时为 UNKNOWN，先补证，无法获取则阻塞。禁止盲修、跳过必验项或宣布完成。
- 同一需求基线最多自动跨阶段返工两次。相同失败没有新证据时提前停，恢复会话或切换模块不重置。
  Standard 保留人工 gate，Auto 不跨越升级边界。阶段内 `multi-agent-loop` 的收敛规则保持独立。

### 不可跳过校验

- 引用建模单元时运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh`，校验对象是该单元的持久矩阵 `docs/coverage/<scenario>/<name>.md`（生命周期见 `guides/upstream-coverage.md`）。
- Epic plan 运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-plan-structure.sh`，并以 `cross-agent` 档执行 Plan Review。
- Workflow Verification 完成前运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-review-results.sh` 校验 `WorkflowCheckpoint.Stage Results` / `Review Results` 配对、档位合法性，以及每条 `Review Result` 路径指向的文件真实存在且非空（相对路径以 `--repo-root` 为基准，默认当前目录）。
- 走 modeling exemption 时执行 Modeling Exemption Review，档位不低于 `subagent`（宿主无可用 subagent 时按 `guides/review.md` 降为 `self` 并留痕）。**豁免路径仍必须由 Orchestrator inline 产出 `<module>/modeling` 的 `StageResult` 并登记到 checkpoint**——`check-review-results.sh` 只遍历 `Stage Results` 的 key，缺这条记录会让豁免审查的档位下限完全不被校验。
- Assurance = Strict 时所有阶段派生为 `cross-agent`，且**不可降档**——缺少授权必须阻塞或升级，不得静默降级为名义 Strict。
- High Risk 模块的 test / implementation 阶段派生为 `cross-agent`；该条可因缺少授权按 `guides/review.md` 逐级降档（`manual-only` → `subagent`，再叠加 `orchestrator-only` → `self`），但每一次降档都必须在 `StageResult.Review Downgrade Reason` 留痕。
- Epic Plan Review 不可降档。
- 复用阶段仍必须通过最终机械校验；输入签名不匹配时不得复用。
- 按 [交付规则](guides/delivery.md) 执行 `node "$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-delivery.mjs" "$checkpoint" "$report" "$current_target"`，非零退出不得标记完成。

### 补充文件

- Standard：`workflows/standard.md`
- Auto：`workflows/auto.md`
- Epic：`workflows/epic.md`
- Review stage execution：`guides/review.md`

### 完成定义

workflow 完成意味着：澄清已按需完成，建模或豁免已就绪，规格/测试/实现按序完成或被
有效复用，每个内容阶段都有 `StageHandoff`、`StageResult` 和合法档位的审查记录，
checkpoint 与机械校验通过，同一交付目标的代码评审和全部必验场景通过，人工确认已满足。
summary 分开列机械校验、评审、业务验收、已用返工次数、证据路径、未验项和续接动作。

## 引用资料

路径相对 skill 安装目录，即包含本 `SKILL.md` 的目录。

脚本与模板随 skill 一起分发，运行时直接从 skill 目录调用；不需要复制到目标项目仓库。目标项目里没有这些脚本不是合法跳过理由。命令示例中的 `$SPEC_DRIVEN_DEV_SKILL_DIR` 指本 skill 安装目录的绝对路径。

- `workflows/*.md` — Standard / Auto / Epic 模式补充
- `guides/complexity.md` — 复杂度分级与 Review Executor 档位输入
- `guides/risk.md` — 独立风险分级与 High Risk 档位强制
- `guides/reuse.md` — 阶段输入签名、复用与失效传播
- `guides/delivery.md` — 第 10 步的证据格式、补证、根因路由和返工上限
- `guides/review.md` — **Review Executor 三档的唯一真源**：职责划分、派生规则、降档、上游回退、StageResult 审查字段契约。四个内容 worker skill 也引用本文件
- `guides/upstream-ref.md` / `guides/upstream-coverage.md` — 上游追溯规则
- `prompts/exemption-review.md` / `prompts/plan-review.md` — 编排层自有审查 prompt（内容阶段的审查 prompt 已移入各 worker skill）
- `templates/*.md` — 编排产物模板
- `scripts/*.sh` — 机械校验脚本（`check-*.sh`）+ 工作目录初始化（`ensure-workdir-exclude.sh`）
- `scripts/check-delivery.mjs` — 用 Node.js 18+ 核对交付记录与下一步。完整流程需同时安装 `code-review` 和 `validation`
