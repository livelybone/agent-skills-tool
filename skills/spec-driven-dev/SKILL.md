---
name: spec-driven-dev
description: 用户或项目明确要求从需求到验收交付时使用。根据风险补齐缺口，默认可单人完成。只问做法、只做一个阶段或小修不自动启动。
metadata:
  version: 7.0.0
  tags: [spec-driven, orchestration, development-process]
---

# 把需求交付到可验收

## 入口路由

用户要求执行本技能，或可信项目规则、Bot Soul 明确指定本技能且本次请求符合条件时启动。
只要诊断、方案、测试、实现、评审或验收，就做那一段。引用命令、分析流程和安装技能不会启动开发。

- 默认由当前执行者负责结果。`--auto` 自动推进已授权、可判断的部分。用户要求逐步确认时，在约定点等答复。
- `--strict` 或明确要求“完整规范驱动流程”时执行下方正式编排，启用 Strict。`--auto --strict` 同时生效。
- 续做先找同一需求的现有记录。已有正式检查点、明确要求正式阶段交接或项目强制整套审计时，沿用正式编排。
  单独要求一份设计、一个测试编号或独立评审，只落实该要求。不能为省步骤取消已承诺的检查。
- 任何模式都不授予写入、派工、外传、提交、部署或真实环境操作权限。仅在授权、资源和隔离条件满足时派工。
  复杂度本身不要求新代理。明确要求独立执行时，自查不能替代。条件不足就报告该项受阻，继续可独立完成的部分。

## 日常交付

先把用户要观察到的结果和不应破坏的行为说清楚。沿用已有需求、接口、示例与测试，核对它们适用的版本。
有现成依据就直接使用。只有未决选择会改变结果、权限或不可逆后果时才问。局部且可撤销的实现细节自行决定。

按缺口选择同级技能，不必逐一调用。缺少决定成败的条件用 `requirements-clarification`。
实体、状态或约束改变时用 `modeling-first`。需要协商跨模块契约时用 `tech-spec-writing`。
需要检验新规则或补回归时用 `test-design-and-implementation`。按已确认规格实现用 `feature-implementation-from-spec`。
只需在原任务中保留足以复核的证据，无需建立阶段目录、补标签或扮演多个角色。

改动集中在获准范围内，保留用户工作。先检查关键失败路径，能复现就留改前证据，再对最终版本验证。
涉及权限、资金、持久化或不可逆影响时，先核实授权与影响面，优先隔离演练，检查失败时能否恢复。
不能安全执行的动作留待确认。风险高时增加能发现错误的检查，不能用更多文档代替。

## 完成定义

分别回答两个问题，可复用同一版本的有效证据。

1. 改动是否正确，原有行为是否保留？检查实际差异，运行相关测试，按需用 `code-review` 深查回归。
2. 用户目标是否实现？用 `validation` 的方法从实际入口重放必验场景，核对版本、环境、预期和观察。
   本地测试不证明线上可用。只有自验就明确写自验。

已证实的缺陷按根因修正，重验受影响的场景。只有缺证时先补证，拿不到就标 UNKNOWN。
相同失败没有新信息时停止重复尝试。结果中交代改了什么、证据和未验项，不把必要条件未满足的工作报为完成。

## 编排契约

**以下只供正式编排**。工作流文件、模板和脚本相对本技能目录。正式模式需安装所用的同级阶段技能、
`code-review` 与 `validation`。独立多轮审查另需获准使用 `multi-agent-loop`。先核实条件，不能伪造通过或降为日常交付。

### Stage Registry

| 步骤 | 阶段与交接 |
|---|---|
| 1–2 | `intake` 固定需求基线、范围和必验编号。`clarification` 按需澄清，主控负责询问，无独立审查。 |
| 3–4 | `modeling` 用 `modeling-first`。豁免须按[豁免审查](prompts/exemption-review.md)核对，仍记录 modeling 的结果。 |
| 5–6 | 仅 Epic 先做 `plan`，按[计划审查](prompts/plan-review.md)独立复核。 |
| 7–9 | `tech-spec` → `test-design-and-implementation` → `feature-implementation`，依次用 `tech-spec-writing`、`test-design-and-implementation`、`feature-implementation-from-spec`。 |
| 10 | `verification` 或 `epic-summary`，按[交付规则](guides/delivery.md)核验、定向返工或阻塞。 |

### Epic gate

能拆为至少两个各自可交付、独立验收、分批发布的单元才走 [Epic](workflows/epic.md)，按依赖顺序对各模块重复 7–9。
同一行为跨多个技术层仍是 Single。分别判断[复杂度](guides/complexity.md)与[风险](guides/risk.md)。

### 交接与核验

- 交互选 [Standard](workflows/standard.md) 或 [Auto](workflows/auto.md)。分别记录内容执行与审查授权，
  未获准按 `orchestrator-only` 和 `manual-only`。正式编排默认 Adaptive，按[审查规则](guides/review.md)派发与核实。
  Strict 全部审查和任何 Epic Plan Review 都须 `cross-agent`，缺授权或执行者则阻塞，不降档。
- 首次写入前确认权限，执行 `scripts/ensure-workdir-exclude.sh`。在 `.spec-driven-dev/<run>/<module>/`
  维护[检查点](templates/workflow-checkpoint.md)与[决策日志](templates/decision-log.md)，各阶段在 `<stage-key>/`
  按模板写[交接](templates/stage-handoff.md)与[结果](templates/stage-result.md)。Single 两级均为 `single`，
  Epic 用计划名和模块名，公共部分用 `_workflow`。阶段、审查和产物以 `<module>/<stage-key>` 配对。
- 只有产物、审查证据、`done` 结果和要求的人工确认齐全才推进。`blocked-upstream` 由主控回到根因阶段。
  [复用或恢复](guides/reuse.md)先核签名与授权，保留同一基线的返工历史，输入变化只使相关证据失效。
- Epic 校验 `scripts/check-plan-structure.sh`，引用模型时按[持久矩阵](guides/upstream-coverage.md)执行
  `scripts/check-upstream-coverage.sh`。完成前运行 `scripts/check-review-results.sh`，另核实记录内容与实际独立性。
  第 10 步按[交付记录](guides/delivery.md#记录与运行)运行 `scripts/check-delivery.mjs`，独立核对观察来源。
  仅有完成声明或缺同版记录时为 UNKNOWN。评审和全部必验均通过才收口。同一基线自动跨阶段返工最多两次。
