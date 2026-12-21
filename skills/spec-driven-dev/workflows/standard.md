# Standard 模式工作流

Standard 是人工交互策略：在关键 gate 处等待确认。它不代表严格审查强度；Review
强度由 Assurance、Complexity 与 Risk 决定。

## 模式语义

- Standard 不改变 10 步阶段顺序，也不隐含 Assurance = Strict。
- Standard 在 Intake 阶段必须确认 `Worker Execution Policy` 与 `Review Runner Policy`。
- `Worker Execution Policy = subagent-allowed` 时，内容阶段按正常 Stage Worker 协议委派；`orchestrator-only` 时，只能在本文件明确允许 inline 的场景内由 Orchestrator 执行，否则停为 blocker 或升级给用户。
- `Review Runner Policy = cross-agent-allowed` 时，审查可使用 `cross-agent` 档；`manual-only` 时按 `guides/review.md` 降为 `subagent`。
- 内容阶段的审查由 worker 执行，Orchestrator 只派发 `StageHandoff.Review Executor` 档位并从
  `StageResult` 登记结果。档位派生规则见 `guides/review.md`。
- `skipped` 不是合法值；每个内容阶段都必须有审查记录，最低档是 `self`。
- 关键人工 gate 必须把用户裁决写入 `DecisionLog`，并把可续接事实并入 `WorkflowCheckpoint.Context Summary`。

## 内容阶段执行协议

内容阶段均遵循 `SKILL.md` 的 orchestration contract：Orchestrator 写 `StageHandoff`，Stage Worker 产出 artifact + `StageResult`，Orchestrator 读取二者判断 gate。

Clarify If Needed 是例外：Orchestrator 直接与用户交互。用户回答后，简单澄清由 Orchestrator inline 产出 `ClarifiedRequirement` + `StageResult`；复杂澄清在 `Worker Execution Policy = subagent-allowed` 时写 `StageHandoff` 委派 `requirements-clarification` subagent 整理，否则停为 blocker 或要求用户授权。

Inline 规则：Trivial 阶段可 inline，但必须满足三项留痕：Decision Log 写明 inline 原因、产出等价 `StageResult` 摘要、checkpoint 记录 artifact 与 stage result。Simple 阶段默认使用 Stage Worker；只有单问题澄清、无正式下游 artifact、且不会进入后续 worker 链路时才可 inline。Medium / Complex 阶段必须使用 Stage Worker；若 `Worker Execution Policy = orchestrator-only` 或宿主平台没有可用 subagent，只能停为 blocker 或要求用户授权，不得静默降级为 Orchestrator inline。

## 人工 Gate Overlay

| 阶段 key | Standard 人工 gate | 失败回退 |
|----------|--------------------|----------|
| `clarification` | 确认 `Goal / Actors / Trigger / In Scope / Out of Scope / Acceptance Signals` 足以支持建模 | 澄清结果改变主路径语义时，后续建模草稿失效 |
| `modeling` | 确认建模单元已就绪、未绕过 `modeling-first` 手编模型、`StageResult` 已带审查字段；若豁免，checkpoint 记录结构化 `modeling_exemption` 并执行步骤 4 | 模型缺项或聚合边界错误时，回到 `modeling-first` 并使下游 handoff 失效 |
| `plan` | Epic 时确认模块边界、依赖顺序、契约落位合理 | plan 变更模块边界或契约时，下游 tech spec / test / implementation handoff 失效 |
| `tech-spec` | 确认 TechnicalSpec 足以支持测试设计 | 需求语义问题回 clarification；模型缺口回 modeling；plan 边界问题回 plan |
| `test-design-and-implementation` | 确认关键规则、主流程、危险边界都被转换成测试约束，且 worker 已完成场景审查 + 测试代码审查 + 交接就绪度自检 | 测试阶段暴露 spec 语义缺口时，worker 上报 `blocked-upstream`，Orchestrator 回到 tech spec |
| `feature-implementation` | 确认交付与 scope 对齐，未偷偷扩写流程外语义 | spec / test / model 语义冲突时，回到最上游真实冲突点 |

## Review Overlay

档位派生、降档、prompt 归属、失败回退和 checkpoint 更新规则见 `guides/review.md`。档位
取决于 Assurance、Complexity 与 Risk，而不是 Interaction。

若 `Review Runner Policy = manual-only`，Orchestrator 不得使用 `cross-agent` 档；命中该档的
阶段降为 `subagent`。**不可降档的有两项**——`Assurance = Strict` 的所有阶段与 Epic Plan
Review——缺少授权时必须记录为 `blocked:<reason>` 或升级给用户，不得改写档位蒙混过关。
Strict 不可降档的理由：用户显式索要最高强度，静默降到 `subagent` 等于交付一个名义上
Strict、实际不是的 workflow。

每个内容阶段完成后必须同时：

- 从 `StageResult` 抄取 `Review Executor` + `Review Result`，写成
  `<checkpoint-key>: <executor>:<path>`。
- 在 Decision Log 写明 Complexity、Risk、派生档位与实际档位；发生降档时写明
  `Review 降档：<原始档位> → <实际档位> + 原因`。
- 保持上一 content 阶段的 Context Summary 不丢失。

`StageResult.Status = blocked-upstream` 时不登记本阶段完成，改按 `Upstream Blocker` 回退，
并在 Decision Log 记录回退目标与理由。

## Workflow Verification

由 Orchestrator 执行：

1. 运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh` 对**持久矩阵文件** `docs/coverage/<scenario>/<name>.md` 做机械校验（多单元场景按 `guides/upstream-coverage.md` 分别执行）。校验对象是持久矩阵，不是 `DeliveredChange` 里的增量视图章节。
2. 运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-review-results.sh --checkpoint <path>`，确认每个内容 stage（Clarification 除外）都有对应 `Review Results` 且档位合法，且每条 `Review Result` 路径指向的文件真实存在且非空（相对路径以 `--repo-root` 为基准，默认当前目录，仓库根之外运行时须显式传）。
3. 按 [交付规则](../guides/delivery.md) 核对最终代码评审与业务验收，运行 `check-delivery.mjs`。
   评审或验收失败，给出建议回退阶段和依据，保留人工确认。缺证只补证，无法补齐时报告阻塞。
4. 汇总当前状态、各阶段 Review Executor 档位与降档理由、blockers / unfinished items / residual risks，以及下一次会话如何从 checkpoint 续接。

失败回退：

- Matrix exit 2 → 回到产生非法 upstream-ref 的阶段。
- Matrix exit 3 → 回到 `feature-implementation-from-spec`，在持久矩阵中补齐缺失锚点的行或追加有效 NOT APPLICABLE 理由。注意持久矩阵下"本轮不涉及"不是合法的 NOT APPLICABLE 理由——缺行意味着该锚点从未被任何增量覆盖过。
- Matrix exit 4 → 按位置失真所在列回到对应 worker（Spec / Test / Impl）。位置应优先写 token 形式（`Test 位置` 用 Scenario ID，`Impl 位置` 用符号名），行号在持久矩阵中会随无关编辑腐烂。
- Matrix exit 5 → Orchestrator 修复 matrix 文件本身。

## Decision Log 补充

Decision Log 字段见 `templates/decision-log.md`。Standard 模式特有补充：

- `模式` 字段写 `standard`，并单独记录 `Assurance = adaptive | strict`。
- Intake 阶段必须记录用户选择的 `Worker Execution Policy` 与 `Review Runner Policy`；用户未明确回答时分别记录为 `orchestrator-only` 和 `manual-only`。
- 每个内容阶段条目必须填 `Review Executor` 与 `Review 降档` 两个字段。
- 所有人工 gate 的用户裁决必须记录；完成时用户应清楚 workflow 当前是 `done` 还是 `blocked`。
