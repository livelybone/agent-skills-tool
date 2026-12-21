# 正式编排中的 Standard

只在[入口路由](../SKILL.md#入口路由)要求正式编排时使用。Standard 在下表的关键节点保留人工确认。
Auto 共用交接和校验，等待条件由 [Auto](auto.md) 决定。二者都不改变审核强度或扩大权限。

## 内容阶段执行协议

主控核实当前授权，记录 `Worker Execution Policy` 与 `Review Runner Policy`。主控负责向用户澄清，
可自行整理结果。内容由当前执行者完成，或在确实需要且已获准时委派。`orchestrator-only` 时不派原生子代理。
若用户或项目明确要求独立执行，不得改成主控自做。

按[编排契约](../SKILL.md#编排契约)先写 `StageHandoff`，包括预期产物与 `Review Executor`。
内容执行者按对应技能的正式要求产出成果与 `StageResult`。自行生产也要遵守相同审查与登记要求。
审查由[审查规则](../guides/review.md)派定，授权与资源不足时只允许有依据的档位调整。
Strict 和 Epic Plan Review 必须使用 `cross-agent`，缺少执行条件时报告阻塞。记录人工裁决和可续接事实。

## 人工 Gate Overlay

| 阶段 key | Standard 人工 gate | 失败回退 |
|----------|--------------------|----------|
| `clarification` | 确认 `Goal / Actors / Trigger / In Scope / Out of Scope / Acceptance Signals` 足以支持建模 | 澄清结果改变主路径语义时，后续建模草稿失效 |
| `modeling` | 确认建模单元已就绪、未绕过 `modeling-first` 手编模型、`StageResult` 已带审查字段；若豁免，checkpoint 记录结构化 `modeling_exemption` 并执行步骤 4 | 模型缺项或聚合边界错误时，回到 `modeling-first` 并使下游 handoff 失效 |
| `plan` | Epic 时确认模块边界、依赖顺序、契约落位合理 | plan 变更模块边界或契约时，下游 tech spec / test / implementation handoff 失效 |
| `tech-spec` | 确认 TechnicalSpec 足以支持测试设计 | 需求语义问题回 clarification；模型缺口回 modeling；plan 边界问题回 plan |
| `test-design-and-implementation` | 确认关键规则、主流程、危险边界都被转换成测试约束，且 worker 已完成场景审查 + 测试代码审查 + 交接就绪度自检 | 测试阶段暴露 spec 语义缺口时，worker 上报 `blocked-upstream`，Orchestrator 回到 tech spec |
| `feature-implementation` | 确认交付与 scope 对齐，未偷偷扩写流程外语义 | spec / test / model 语义冲突时，回到最上游真实冲突点 |

## 记录与回退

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

1. 只在引用上游模型时运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh` 对**持久矩阵文件** `docs/coverage/<scenario>/<name>.md` 做机械校验（多单元场景按 `guides/upstream-coverage.md` 分别执行）。校验对象是持久矩阵，不是 `DeliveredChange` 里的增量视图章节。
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
