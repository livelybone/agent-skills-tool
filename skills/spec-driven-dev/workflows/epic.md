# 正式编排中的 Epic

使用前先核对 [Epic gate](../SKILL.md#epic-gate)。各模块独立验收，是否可以派工按主控当次授权判断。

Epic 场景下，`spec-driven-dev` 先负责多单元建模和 plan，再按 plan 依赖顺序把每个模块
独立跑 tech-spec → test → implementation 内容序列。内容阶段的审查由各 worker 执行，
档位由 Assurance、Complexity 与 Risk 派生；Plan Review 始终以 `cross-agent` 档强制执行。

通用阶段序列、内容阶段 handoff / result 契约、审查契约由 `SKILL.md` 定义；Review Executor
档位与上游回退机制由 `guides/review.md` 定义。本文件只描述 Epic 特有的阶段组合方式、模块
维度 task-name、并行约束、回流规则和 Decision Log 补充。

## Epic 主路径（沿用 10 步编号）

Epic 维度（只跑一次，对应 `SKILL.md` 的 10 步编号）：

```
3.  Multi-unit Modeling（含 modeling-first 内部建模审查）
4.  Modeling Exemption Review（仅走豁免时；走实际建模时由步骤 3 内部审查替代）
5.  Plan If Epic + Mechanical Checks（check-plan-structure.sh + check-upstream-coverage.sh）
6.  Plan Review（Epic 强制，cross-agent 档）
```

模块维度（按 plan 依赖顺序，对每个模块依次跑）：

```
7.  Tech Spec（模块 M，含 tech-spec-writing 内部 spec 审查）
8.  Test Design And Implementation（模块 M，含场景审查 + 测试代码审查）
9.  Feature Implementation（模块 M，含 impl 审查）
```

Epic 收尾（所有模块完成后跑一次）：

```
10. Workflow Verification And Summary（Epic）
```

## 步骤 3 — Multi-unit Modeling

- 调用 `modeling-first` 识别所有受影响的 `docs/models/<scenario>/<name>.md`
- `modeling-first` 在自己的 Step 8 审查本次产出或更新的**全部**建模单元，档位取
  `StageHandoff.Review Executor`；Orchestrator 从 `StageResult` 登记结果
- 不允许没有模型就直接切模块

## 步骤 4 — Modeling Exemption Review（仅豁免路径）

- 只在走建模豁免（不调用 `modeling-first`）时执行；走实际建模时由步骤 3 的 worker 内部
  审查替代，本步骤跳过
- 执行：按 `guides/review.md` 的 `exemption-review` 配置审查 checkpoint 的
  `modeling_exemption` 字段
- 档位：任意模式任意复杂度均强制，不低于 `subagent`；`Assurance = Strict` 时 `cross-agent` 且不可降档。仅 Adaptive 下、宿主无可用 subagent 时才可降为 `self` 并留痕

## 步骤 5 — Plan

Plan 回答四个问题：

1. `What`：有哪些模块
2. `Order`：模块依赖顺序如何
3. `Contract`：模块间契约是什么
4. `Risk`：每个模块的 Risk Level 与派生证据是什么

Plan 不回答实现细节；实现细节属于后续 worker 阶段。

Plan 产出后，orchestrator 也必须写一个 `StageResult`，并以 `_workflow/plan` key 登记到 `WorkflowCheckpoint.Stage Results`，用于和步骤 6 Plan Review 做机械配对。

## 步骤 5a — Mechanical Checks

Plan 生成后必须通过：

- `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-plan-structure.sh --plan <plan.md> --upstream <Epic 涉及的所有聚合来源单元>`
- `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh`（按 `guides/upstream-coverage.md` 的 Epic 多模块调用方式覆盖所有引用）

未通过时，不允许进入步骤 6。

## 步骤 6 — Plan Review（Epic 强制）

- 执行：按 `guides/review.md` 的 `plan-review` 配置启动独立审查，档位恒定 `cross-agent`
- Auto + Standard 两种模式下 Epic 场景**都强制执行**（Epic 的 Plan 是编排骨架，无法跳过），
  且**不可降档**——缺少 cross-agent 授权时必须阻塞或升级
- Review 是否进入下一轮完全由 `multi-agent-loop` 的收敛协议决定，不预设多轮

## 步骤 7-9 — Route Modules

对 plan 中的每个模块 M，按依赖顺序执行内容序列。每个阶段的审查在 worker 内部完成，
Orchestrator 派发档位并登记结果：

| 子步 | 阶段 | 执行规则 |
|------|------|---------|
| 7 | Tech Spec（M） | 写模块级 `StageHandoff`（含按模块 Complexity / Risk 派生的 `Review Executor`），stage worker 使用 `tech-spec-writing`；输入：该模块 plan 条目 + 模块涉及的建模单元；输出 TechnicalSpec + 内部 spec 审查 + `StageResult` |
| 8 | Test Design & Implementation（M） | 写模块级 `StageHandoff`，stage worker 使用 `test-design-and-implementation`；输出测试产物 + 场景审查 + 测试代码审查 + Red Run + `StageResult`；High Risk 时档位强制 `cross-agent` |
| 9 | Feature Implementation（M） | 写模块级 `StageHandoff`，stage worker 使用 `feature-implementation-from-spec`；输出 DeliveredChange + 内部 impl 审查 + `StageResult`；High Risk 时档位强制 `cross-agent` |

模块内部**严格串行**：7 的 `StageResult.Status = done` 且审查结果已登记前不得进入 8；
8 未完成前不得进入 9。任一阶段返回 `blocked-upstream` 时，按 `Upstream Blocker` 回退到
该模块的上游阶段（或 Epic 级步骤 3 / 5），不继续推进。

**模块之间**是否可并行，由 plan 的依赖关系决定：

- 无依赖的模块可并行启动（独立的 `WorkflowCheckpoint` + 独立的 `.agent-loop/<review-name>-<module>/` 工作目录）
- 有依赖的模块必须等上游模块完成步骤 9 才能启动自己的步骤 7

Epic 下所有模块实现 artifacts 都必须落在 Epic name 目录下。推荐路径：`.spec-driven-dev/<EpicName>/<ModuleName>/<StepName>/handoff.md` 与 `.spec-driven-dev/<EpicName>/<ModuleName>/<StepName>/stage-result.md`。Epic 级步骤使用 `.spec-driven-dev/<EpicName>/_workflow/<StepName>/...`。

### Task-name 规范

走 `cross-agent` 档时，`multi-agent-loop` task-name 必须带模块标识，以便多模块并行：

- `<review-name>-<module>`（`<review-name>` 取审查自身的名字，不是被审查阶段的 stage key，定义见 `guides/review.md`）；轮次只记录在 `.agent-loop/<task-name>/r<N>/` 和 checkpoint `round` 字段中
- 例：`spec-review-payment`、`impl-review-order`、`plan-review-_workflow`
- **禁止**跨模块复用同一 task-name（如 `spec-review`——会和其他模块冲突）
- 该规范同时适用于 worker 内部审查（worker 在编排语境下按本规范命名）与编排层自有审查

### 并行模块的约束

同一 orchestrator session 的工作上下文和 WorkflowCheckpoint 状态是共享的——无法为多个模块同时维护独立的 `Current Module` / `Context Summary`，宿主 harness 一旦压缩会同时影响所有在途模块。因此并行执行无依赖模块时，必须二选一：

- **方案 A（默认，推荐）**：同一 orchestrator session 内**串行**执行所有模块，即使 plan 允许并行。模块步骤使用 `.spec-driven-dev/<EpicName>/<ModuleName>/checkpoint.md`，Epic 级步骤使用 `.spec-driven-dev/<EpicName>/_workflow/checkpoint.md`
- **方案 B**：真正并行时，**每个并行模块启动独立的 orchestrator session**（如独立的 Claude Code 会话）。每个 session 只维护 `.spec-driven-dev/<EpicName>/<ModuleName>/checkpoint.md`，互不干扰
- **禁止**：同一 orchestrator session 内真正并行推进多模块——会造成模块间上下文互相覆盖

方案选择必须在 Decision Log 的 Plan Review 决策条目中显式记录（`并行策略: serial | multi-session`）。

## 步骤 10 — Workflow Verification And Summary

完成所有模块后，主控在 `_workflow` 按 [交付规则](../guides/delivery.md) 检查组合版本。
核实各模块与跨模块场景，运行 `check-delivery.mjs`。所有模块共用主检查点的返工历史，
仅重做受影响模块。汇总时逐项说明以下结果。

- 每个模块分别是 `done` / `partially-done` / `blocked`
- 每个模块的 Upstream Coverage Matrix 是否通过机械校验
- 每个模块各阶段的 Review Executor 档位、降档理由与关键裁决结果
- 整个 Epic 是否可以标记 `done`（所有模块完成，机械校验、组合评审与业务验收均通过）、`partially-done`（部分模块完成）还是 `blocked`

## Epic 回流规则

如果后续阶段发现上游边界错误，回流顺序如下：

- 模型错了 → 回到步骤 3，修模并重跑 `modeling-first` 内部审查 + 可能触发步骤 6（Plan Review）重审
- 模块边界或契约错了 → 回到步骤 5，修 plan 后重进步骤 5a（机械校验）+ 步骤 6（Plan Review）
- 某模块的 tech spec 错了 → 该模块回到步骤 7（含内部 spec 审查）
- 某模块的 tests 错了 → 该模块回到步骤 8（含场景审查 + 测试代码审查）
- 某模块的实现错了 → 该模块回到步骤 9（含内部 impl 审查）

worker 主动上报 `blocked-upstream` 时，回退目标以 `StageResult.Upstream Blocker` 为准，
合法目标见 `guides/review.md` 的「上游回退」节。

若 plan 被重开（步骤 5-6 重跑），按 `guides/reuse.md` 比较模块边界、契约、Risk 与输入
签名；只有实际输入变化的下游 handoff 视为 stale：

- 未开始的模块直接使用新 plan 重新启动
- 进行中的模块停在当前步骤；输入签名不变可继续，变化则回退到最早 stale 阶段

## Epic 完成条件

Epic workflow 完成时，应满足：

- 所有需要的建模单元已就绪且通过 `modeling-first` 内部建模审查（或走豁免时通过步骤 4 Exemption Review）
- `plan.md` 已通过机械校验 + Plan Review
- 每个模块都已按顺序完成或复用对应 worker，并记录合法档位的审查结果
- 每个模块的内容阶段都有可定位的 `StageResult`
- 每个模块的 `WorkflowCheckpoint` 已通过 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-review-results.sh`
- 每个模块涉及建模单元的持久矩阵 `docs/coverage/<scenario>/<name>.md` 已建立或更新，并通过 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh`（多单元按 `guides/upstream-coverage.md` "Epic 多模块场景的调用方式" 分别校验）。Epic 通常是某单元首次建立矩阵的时机，此时必须全量枚举该单元的锚点
- 每个模块的最终状态都能由 checkpoint 清晰说明
- 组合交付的评审和所有必验项有同一目标上的通过证据，人工 gate 已满足
- orchestrator 能输出整个 Epic 当前是 `done`、`partially-done` 还是 `blocked`

## 模式差异

Epic 场景继承 Standard / Auto 的通用模式语义；本节只列 Epic 特有差异：

- **Interaction = Auto**：不等待普通人工 gate，不改变 Review Executor 档位。
- **Interaction = Standard**：保留各 content 阶段人工 gate，不改变 Review Executor 档位。
- **Assurance = Strict**：步骤 3 / 6 / 7 / 8 / 9 的审查全部派生为 `cross-agent`；走豁免时步骤 4 同样 `cross-agent`。**全部不可降档**，缺少授权必须阻塞或升级。
- **Assurance = Adaptive**：
  - 步骤 3 的建模审查按 Complexity 派生档位；走豁免时步骤 4 恒定不低于 `subagent`（宿主无可用 subagent 时可降为 `self` 并留痕——本条位于 Adaptive 小节，Strict 见上）。
  - 步骤 6 恒定 `cross-agent` 且不可降档。
  - 步骤 7 按模块 Complexity 派生档位。
  - 步骤 8 / 9 按模块 Complexity 派生，High Risk 时强制 `cross-agent`。
- `Review Runner Policy = manual-only` 时命中 `cross-agent` 的阶段降为 `subagent` 并留痕；
  不可降档的两项——`Assurance = Strict` 的所有阶段与步骤 6——必须阻塞或升级。

## Decision Log 补充

Decision Log 字段见 `templates/decision-log.md`。Epic 特有补充：

- `当前阶段` 字段须使用 checkpoint key，形如 `<module>/tech-spec` / `<module>/test-design-and-implementation`
- 内容阶段条目把 worker 上报的档位写入 `Review Executor`，降档写入 `Review 降档`；编排层
  自有审查（步骤 4 / 6）另写 `Review stage key`
- Epic 维度阶段（步骤 3–6 + 10）写 `当前阶段` 为 `_workflow/modeling` / `_workflow/plan` / `_workflow/epic-summary`
- 走 `cross-agent` 档且跨多轮时，task-name 保持 `<review-name>-<module>`，按 `r1/r2/r3` 记轮次到 `Review 轮次` 字段
