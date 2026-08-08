# Stage Result（阶段结果）

**Stage**: `<clarification | modeling | plan | tech-spec | test-design-and-implementation | feature-implementation>`
`StageResult` 用于内容类 handoff 边界。Epic Plan 使用 orchestrator 产出的 StageResult，以便和 Plan Review 机械配对；Review 与 Verification 阶段的结果记录在 checkpoint / review artifact 中。
默认路径：`.spec-driven-dev/<run>/<module>/<stage-key>/stage-result.md`，并与对应 `handoff.md` 放在同一 `<stage-key>` 目录。
**Module / Scope**: `<module-name | single | _workflow>`
**Checkpoint Key**: `<module>/<stage-key>`
**Status**: `<done | blocked | blocked-upstream | failed>`
**Worker Skill Used**: `<skill-name or inline>`
**Handoff**: `<path-to-stage-handoff>`
**Requirement Baseline ID**: `<same value as handoff>`
**Input Signature**: `<same value as handoff>`
**Risk Level**: `<Normal | High>`
**Upstream Blocker**: `<none | <target-stage> + <reason>>`
**Review Executor**: `<cross-agent | subagent | self>`
**Review Executor Derived**: `<orchestrator 派发的原始档位 | self-derived>`
**Review Downgrade Reason**: `<none | 具体降级原因>`
**Review Result**: `<review record path>`

## 产出 artifact

- `<path>: <purpose>`

## 变更文件

- `<path>: <purpose>`

## 验证执行

- `<command or check>: <pass | fail | not-run> - <short note>`

## 阶段摘要

- `<max 10 bullets; facts only>`

## 阻塞项

- `none`

## 未决问题

- `none`

## 审查记录

> `subagent` / `self` 档的审查记录落点。`cross-agent` 档写 `none`（记录在
> `.agent-loop/<task-name>/r<N>/agent-judgment.md`）。

- `none`
- 或每条 finding 一行：`[<id>] <Severity> <finding> → <裁决：修复 / 不修 + 理由 / blocked-upstream>`

## Checkpoint 增量

- `<facts the orchestrator must merge into WorkflowCheckpoint.Context Summary>`
- `<artifact index updates>`
- `reuse-decision: stale:<stage executed because ...>`（首次执行写 `not-found`）
- `next-action: route next stage`（`Status = blocked-upstream` 时写 `roll back to <target-stage>`）

## 审查字段说明

审查归 worker 所有，orchestrator 不再为内容阶段启动独立 Review stage。本节四个字段是
orchestrator 唯一的审查证据源。

**机械校验的实际边界**：`check-review-results.sh` 只读 `WorkflowCheckpoint`，**不解析
`StageResult` 的内容**。它校验的是 orchestrator 转录后的
`Review Results: <executor>:<path>` 条目——缺条目、档位非法、重复条目、以及**路径指向的
文件不存在或为空**会被拒绝；但脚本不读那个文件里写了什么，也发现不了 `StageResult` 本身
缺字段。orchestrator 必须在转录时人工确认四个字段齐全，
缺失即停为 blocker，不得凭空补一个档位值。

- `Review Executor`：本阶段实际使用的审查执行器。语义与派生规则见
  `guides/review.md`；`skipped` 不是合法值，最低档是 `self`。
- `Review Executor Derived`：`StageHandoff.Review Executor` 的原值。worker 独立调用
  （无 handoff）时写 `self-derived`。与 `Review Executor` 不一致即为降档。
- `Review Downgrade Reason`：降档时必填，写明宿主平台或授权限制的具体原因。
- `Review Result`：审查记录路径。`cross-agent` 写
  `.agent-loop/<task-name>/r<N>/agent-judgment.md`；`subagent` / `self` 写**本
  `StageResult` 自身路径 + `#审查记录`**（见上方「审查记录」节），例如
  `.spec-driven-dev/single/single/tech-spec-result.md#审查记录`。落点固定在
  `StageResult` 内，是为了不要求每个 worker 的产物模板各自新增审查小节——
  `StageResult` 本来就是审查证据的载体。worker 独立调用（无 `StageResult`）时
  把同样的裁决清单直接输出给用户，不伪造路径。

## 上游回退（`blocked-upstream`）

worker 内部审查发现的问题指向**上游阶段产物**时，worker 不得跨 stage 自行回退，也不得
在本阶段就地修复。必须停下并写：

- `Status: blocked-upstream`
- `Upstream Blocker: <target-stage> + <reason>`

`<target-stage>` 取 `SKILL.md` Stage Registry 的 stage key，合法回退目标见
`guides/review.md` 的「上游回退」节。orchestrator 读到后执行回退并使受影响的下游阶段
stale。`Status = done` 时 `Upstream Blocker` 写 `none`。
