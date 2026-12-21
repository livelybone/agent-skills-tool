# Stage Handoff（阶段交接）

本模板只定义 orchestrator 路由给内容阶段 worker 的持久记录。Review 阶段使用 `multi-agent-loop` task 文件，不使用 `StageHandoff`。

默认路径：`.spec-driven-dev/<run>/<module>/<stage-key>/handoff.md`。`<run>` 在 Epic 场景使用 Epic name，非 Epic 固定为 `single`；`<module>` 在 Epic 模块步骤使用 plan 模块名，Epic 级步骤使用 `_workflow`，非 Epic 固定为 `single`；`<stage-key>` 使用 Stage Registry 中的 stage key。

**Handoff ID**: `<stage>-<module-or-scope>-<timestamp>`
**Stage**: `<clarification | modeling | tech-spec | test-design-and-implementation | feature-implementation>`
**Checkpoint Key**: `<module>/<stage-key>`
**Execution Mode**: `<stage-worker | inline>`
**Worker Execution Policy**: `<subagent-allowed | orchestrator-only>`
**Review Executor**: `<cross-agent | subagent | self>`
**Requirement Baseline ID**: `<same stable baseline id as checkpoint>`
**Complexity**: `<Trivial | Simple | Medium | Complex>`
**Risk Level**: `<Normal | High>`
**Risk Evidence**: `<derived evidence>`
**Input Signature**: `<algorithm>:<digest>`
**Input Signature Sources**:
- `<requirement/artifact/code-scope path>: <digest or revision>`
**Source Artifacts**:
- `<path-or-summary-1>`
- `<path-or-summary-2>`
`Source Artifacts` 是持久化上游文件或已批准摘要；不要在这里重复临时笔记。
**Target Worker**: `<skill-name for content stages>`
**Modeling Basis**: `<model paths | approved exemption>`
**Allowed Write Scope**:
- `<paths the worker may modify, or read-only>`
**Confirmed Inputs**:
- `<input-1>`
- `<input-2>`
`Confirmed Inputs` 是 worker 阅读 Source Artifacts 后可以依赖的具体事实。
**Required Output Artifacts**:
- `<artifact path or expected artifact description>`
- `<stage-result path; must follow templates/stage-result.md for content stages>`
**Validation Expectations**:
- `<command or manual check>`
**Blockers**:
- `none`
**Open Questions**:
- `none`
**Notes**:
- `<short routing summary; facts only — no recommended approach / trade-off matrix / leading questions for the worker>`
- 内容默认可由主控直接完成。`subagent-allowed` 允许按需委派，`orchestrator-only` 排除原生子代理。
  只记录本次实际的 Execution Mode。明确要求独立执行而条件不足时报告阻塞。
- 获准委派时只传本阶段范围、材料和约束。执行者按 Target Worker 执行，返回阻塞项，不代替主控联系用户或批准交付。
  内容委派与审查分开判断，主控自做内容不取消独立审查。
- `Input Signature` 的输入清单与计算规则见 `guides/reuse.md`；worker 必须把同一签名复制到
  StageResult。
- `Review Executor` 由 orchestrator 按 `guides/review.md` 的派生规则计算，指明本阶段
  worker 内部审查使用哪一档执行器。worker 不得自行提档或降档；宿主平台不支持时按
  `guides/review.md` 的降档规则退档，并在 StageResult 写明 `Review Downgrade Reason`。
