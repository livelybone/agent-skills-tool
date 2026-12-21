# Workflow Checkpoint（流程检查点）

> **文件命名约定**（每个阶段完成后必须落盘，详见 `../SKILL.md` 的「编排契约」）：
> - **单模块**：`.spec-driven-dev/single/single/checkpoint.md`
> - **Epic 级步骤**：`.spec-driven-dev/<EpicName>/_workflow/checkpoint.md`
> - **Epic 模块步骤**：`.spec-driven-dev/<EpicName>/<ModuleName>/checkpoint.md`
> - **Epic 多 session 并行**：每个并行 session 只维护自己的模块 checkpoint，禁止多个 session 共享同一个 checkpoint 文件

**Run Mode**: `<standard | auto>`
`Run Mode` 必须填写为 `standard` 或 `auto`；检查脚本会拒绝占位符。
**Assurance Profile**: `<adaptive | strict>`
`Assurance Profile` 与 Run Mode 正交；`--auto` 不隐含 `strict`。
**Requirement Baseline ID**: `<stable requirement artifact/path + digest>`
**Acceptance Signals**: `<必验编号的 JSON 数组，例如 ["A1","A2"]>`
**Rework History**: `<自动跨阶段返工的 JSON 数组，仅新基线初始化为 []>`
以上值正式填写时去除反引号。按 [交付规则](../guides/delivery.md) 在主检查点维护，
Epic 模块引用主检查点，不另开预算。交付报告路径登记在下方 Artifact Index。
**Worker Execution Recommendation**: `<subagent-recommended | orchestrator-only-recommended | stage-derived>`
`Worker Execution Recommendation` 不表示授权；Auto + Adaptive 默认 `stage-derived`。
**Worker Execution Policy**: `<subagent-allowed | orchestrator-only>`
`Worker Execution Policy` 在 Intake 阶段确认并写入；`subagent-allowed` 必须来自当前用户消息或项目级 `AGENTS.md` 对 subagent / delegation / parallel agent work 的明确授权。检查脚本会拒绝缺失或占位符。
**Review Runner Recommendation**: `<cross-agent-recommended | manual-only-recommended | stage-derived>`
`Review Runner Recommendation` 不表示授权；Auto + Adaptive 默认 `stage-derived`。
**Review Runner Policy**: `<cross-agent-allowed | manual-only>`
`Review Runner Policy` 在 Intake 阶段确认并写入；`cross-agent-allowed` 必须来自当前用户消息或项目级 `AGENTS.md` 对 cross-agent review / parallel agent work 的明确授权；`manual-only` 禁止 `cross-agent` 档 Review Executor，按 `guides/review.md` 降为 `subagent`；但 `Assurance = Strict` 与 Epic Plan Review **不可降档**，此时必须阻塞或升级，不得改写档位。检查脚本会拒绝缺失或占位符。
**Scope**: `<single-module | epic>`
**Complexity**: `<Trivial | Simple | Medium | Complex>`
**Risk Level**: `<Normal | High>`
**Risk Evidence**: `<derived evidence; never empty>`
**Epic Parallel Strategy** (Epic only): `<serial | multi-session | N/A>`
**Current Stage**: `<intake | clarification | modeling | exemption-review | plan | plan-review | tech-spec | test-design-and-implementation | feature-implementation | verification | epic-summary>`
**Last Completed Stage**: `<same enum as Current Stage>`
**Current Module** (Epic only): `<module-name from plan.md, or N/A>`
**Status**: `<pending | in_progress | done | blocked:<reason> | blocked-upstream:<target-stage> | partially-done>`
**Modeling Status**: `<models-ready | exemption-approved | modeling-blocked>`
**Modeling Exemption**:
- `none`
- or, when exemption is used:
- `clause: <modeling-first skip clause>`
- `clause_source: <file:line>`
- `rationale: <why this change qualifies>`
- `evidence: <files / diff size / untouched modeling areas>`
**Active Review Task**（仅编排层自有审查使用；worker 内部审查不占用本字段）:
- `none`
- `task-name: <review-name>-<module>`
- `runner: <opencode | claude | codex | crush>`
- `round: <1 | 2 | 3>`
- `status: <pending | running | done | error>`
**Artifact Index**:
- `<checkpoint-key>`: `<artifact path>`
**Stage Results**:
- `<checkpoint-key>`: `<stage-result path>`
**Review Results**:
- `<checkpoint-key>`: `<cross-agent | subagent | self>:<review-result-path>`

内容阶段的值从对应 `StageResult` 的 `Review Executor` + `Review Result` 抄取，orchestrator
不改写档位。编排层自有审查（`exemption-review` / `plan-review`）由 orchestrator 直接写入，
key 分别为 `<module>/modeling` 与 `_workflow/plan`。

`skipped` 不是合法值——每个内容阶段都必须有审查记录，最低档是 `self`。档位语义、派生
规则与非法组合见 `guides/review.md`；`scripts/check-review-results.sh` 校验本节。

**Reuse Decisions**:
- `<checkpoint-key>`: `<reused:<stage-result path> input:<signature> | stale:<reason> | not-found>`

`<checkpoint-key>` is `<module>/<stage-key>` from `SKILL.md` Stage Registry, for example `single/modeling`, `_workflow/plan`, or `payment/tech-spec`. Use the same key as the matching Stage Results entry. Clarification is exempt from independent Review. Orchestrator-owned review task names use `<review-name>-<module>` (the review's own name, not the reviewed stage key), for example `exemption-review-single` or `plan-review-_workflow`.
**Context Summary** (跨阶段累积摘要；下一会话冷启动的单一续接基线；每个阶段完成时把本阶段新增的关键信息并入此处):
- `<summary-1>`
- `<summary-2>`
**Known Blockers**:
- `none`
**Next Action**: `<check reuse | route next worker | copy StageResult review fields into Review Results | start orchestrator-owned review (exemption / plan) | check delivery | collect missing evidence | roll back to <target-stage> | wait for user | done>`
**Updated**: `<ISO-timestamp>`
