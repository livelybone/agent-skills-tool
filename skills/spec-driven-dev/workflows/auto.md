# Auto 模式工作流

Auto 是自动交互策略：不等待普通人工 gate。它不代表严格审查强度；Review 强度由
Assurance、Complexity 与 Risk 决定。

## 核心语义

- `--auto` 表示自动推进模式，不等待普通人工 gate。进入条件只见 [入口路由](../SKILL.md#入口路由)。
  无论是用户本次指定还是项目按条件选中，自动推进只适用于本次已授权的操作。
- Auto + Strict 推荐 subagent worker 与 cross-agent review runner；Auto + Adaptive 按阶段
  派生 recommendation，不做全局推荐。Recommendation 不等于 Authorization。
- 只有当前用户消息或项目级 `AGENTS.md` 明确授权 subagent / delegation / parallel agent work / cross-agent review 时，Auto 才能写入 `Worker Execution Policy = subagent-allowed` 与 `Review Runner Policy = cross-agent-allowed`。
- Assurance = Strict 要求 `cross-agent-allowed`；缺少该授权时停为
  `blocked:missing-cross-agent-authorization`。Strict 的 `cross-agent` 档**不可降档**
  （见 `guides/review.md`），不得靠降到 `subagent` 或 `self` 绕过缺失授权。
- Strict 不单独要求 `subagent-allowed`——内容阶段是否需要 subagent worker 由 Complexity
  规则决定，与 Assurance 正交。但 `orchestrator-only` 会把审查档位上限压到 `self`，与 Strict
  的 `cross-agent` 要求冲突，因此 Strict + `orchestrator-only` 同样会阻塞，只是经由审查档位
  规则而非一条独立断言。
- Assurance = Adaptive 不要求在 Intake 阶段预先拥有两项授权；只有当前阶段按 Complexity
  或 Risk 必须使用对应执行器时才阻塞。
- 非 Epic 场景跳过 `plan` / `plan-review`，其余阶段按 Stage Registry 执行。
- Epic 场景按 `workflows/epic.md` 在模块维度重复步骤 7-9。
- 内容阶段的审查由 worker 执行。Orchestrator 在 `StageHandoff` 派发 `Review Executor` 档位，
  从 `StageResult` 登记结果。档位派生规则见 `guides/review.md`；`skipped` 不是合法值。
- `WorkflowCheckpoint.Review Results` 缺项时不得推进到下一内容阶段。
- 只有触发升级边界时才暂停给用户。

## 自动执行 Overlay

| 阶段 | Auto 差异 |
|------|-----------|
| `clarification` | Orchestrator 直接向用户提出必要问题；subagent 不直接与用户交互。澄清阶段不做独立 Review |
| `modeling` | `StageResult.Status = done` 且带审查字段后进入下一阶段；走豁免时 Orchestrator 执行步骤 4 建模豁免审查（始终强制，档位不低于 `subagent`；仅 Adaptive 下宿主无可用 subagent 时可降为 `self` 并留痕，Strict 为 `cross-agent` 不可降档），且仍须 inline 产出 `<module>/modeling` 的 `StageResult` |
| `plan` | 仅 Epic 执行；产出 `StageResult` 并以 `_workflow/plan` key 写入 checkpoint；必须通过 plan / upstream 机械校验，并以 `cross-agent` 档执行 Plan Review |
| `tech-spec` | 按内容阶段规则路由 `tech-spec-writing`；Auto 不额外强制 subagent |
| `test-design-and-implementation` | 按内容阶段规则路由 worker；`StageResult` 必须登记场景、测试文件、Red Run 状态和审查字段 |
| `feature-implementation` | 按内容阶段规则路由 worker；`StageResult` 必须登记 changed files、验证命令、交付状态和审查字段 |
| Review Executor 派发 | Strict 全档 `cross-agent`；Adaptive 按 Complexity × Risk 派生，High Risk 的 test / impl 阶段强制 `cross-agent` |

若 Medium / Complex 内容阶段没有可用 subagent / Stage Worker，Auto 模式必须停为 blocker
并升级；不得把它降级为 Orchestrator inline 内容生产。Trivial / Simple 是否允许 inline
沿用 `workflows/standard.md` 的内容阶段规则，不因 Auto 改变。

## Orchestrator 职责

- 每个内容阶段先生成带 `Review Executor` 的 `StageHandoff`，再启动 Stage Worker，最后读取 `StageResult`。
- 读到 `StageResult` 后必须把 `Review Executor` + `Review Result` 抄进
  `WorkflowCheckpoint.Review Results`；执行、降档或复用均需留痕，缺失时停止推进并补写。
- 每个 stage 都要写 Decision Log，含 `Review Executor` 与 `Review 降档` 字段。
- 每个 stage 完成后立即更新 `WorkflowCheckpoint.Current Stage` / `Last Completed Stage` / `Status` / `Artifact Index` / `Stage Results` / `Review Results`。
- `StageResult.Status = blocked-upstream` 时按 `Upstream Blocker` 回退，合法回退目标见
  `guides/review.md` 的「上游回退」节；不在当前阶段就地修复。

## Workflow Verification

由 Orchestrator 执行：

1. 运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh` 对持久矩阵文件 `docs/coverage/<scenario>/<name>.md` 做机械校验。
2. 运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-review-results.sh --checkpoint <path>`，确认每个内容 stage（Clarification 除外）都有对应 `Review Results` 且档位合法，且每条 `Review Result` 路径指向的文件真实存在且非空（相对路径以 `--repo-root` 为基准，默认当前目录，仓库根之外运行时须显式传）。
3. 按 [交付规则](../guides/delivery.md) 核对最终代码评审与业务验收，运行 `check-delivery.mjs`。
   `rework` 时先核对授权、升级边界并持久记录次数，再按根因回退。`collect` 只补证据，不派修复。
4. 输出 workflow summary，含阶段清单、各阶段 Review Executor 档位与关键裁决、最终交付物、本次增量在各持久矩阵文件中新增/变更的行、残留风险和 checkpoint 续接方式。

失败分流规则同 `workflows/standard.md` 的 Workflow Verification。

## 禁止行为

- 不得因为 `--auto` 提高或降低 Review Executor 档位；只能依据 Assurance、Complexity 与 Risk。
- 不得把 worker subagent 不可用、缺少授权或执行失败改写为 inline 降级；内容生产不可降级，必须停为 blocker 或升级给用户。审查执行器不可用时只能按 `guides/review.md` 降档并留痕，不得改写为不审查；命中不可降档的两项（`Assurance = Strict`、Epic Plan Review）时必须阻塞或升级。
- 不得因为 `--auto` 让 Orchestrator 吞掉内容阶段；内容阶段仍需 handoff + artifact + stage result。
- 不得跳过 `agent-judgment.md` 裁决文件。
- 不得把 worker 模板直接复制回 Orchestrator 中维护。
- 不得在未生成阶段正式产物时伪造「已完成」状态。
- 不得以「上下文太长」为由暂停普通流程；应先完成 Review 收敛并落盘 checkpoint。

## 升级边界

以下情况必须停止自动推进并升级给用户：

- 需求语义本身存在冲突。
- 建模或 plan 需要超出当前权限的边界调整。
- worker 返回的 blocker 会改变后续阶段的核心行为。
- Review 出现无法自主裁决的产品、架构、安全或重大权衡冲突。
- Review 按 `multi-agent-loop` 自身协议触发循环上限且仍未收敛。
- 所有 runner 都不可用。
- 用户明确保留了需要人工确认的 gate。
- [返工限制](../guides/delivery.md) 已触发，或必要证据、根因或权限无法在授权内补齐。

## Auto 模式完成补充

完成条件以 `SKILL.md` 的「完成定义」为准。Auto 模式的 workflow summary 额外列出
Assurance、Complexity、Risk、各阶段 Review Executor 档位与降档理由、复用决策，以及所有
升级边界触发点。
