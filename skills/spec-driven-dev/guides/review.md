# Review Execution Guide

本文件是**审查执行档位（Review Executor）的唯一真源**。`spec-driven-dev` 与四个内容
worker skill（`modeling-first`、`tech-spec-writing`、`test-design-and-implementation`、
`feature-implementation-from-spec`）都引用本文件，不各自重定义档位语义。

本文件不定义 workflow mode，也不定义阶段顺序。

## 职责划分

内容产物的审查**归产出该产物的 worker skill 所有**。orchestrator 不再为 tech-spec /
test / implementation / modeling 启动独立 Review stage。

| 审查 | 归属 | 被审查产物 |
|------|------|-----------|
| 建模审查 | `modeling-first` | `docs/models/<scenario>/<name>.md` |
| Spec 审查 | `tech-spec-writing` | `TechnicalSpec` |
| 场景审查 / 测试代码审查 | `test-design-and-implementation` | 测试场景 / 可执行测试 + Red Run |
| 实现审查 | `feature-implementation-from-spec` | `DeliveredChange` + 实现代码 |
| **建模豁免审查** | `spec-driven-dev` | `WorkflowCheckpoint.modeling_exemption` |
| **Epic Plan 审查** | `spec-driven-dev` | `plan.md` |

orchestrator 只保留最后两项——它们审查的是**编排层自己的产物**，不属于任何 worker：
走豁免时根本不会调用 `modeling-first`；`plan.md` 由 orchestrator 产出。

## Review Executor 三档

| 档位 | 机制 | 成本 | 独立性 |
|------|------|------|--------|
| `cross-agent` | 通过 `multi-agent-loop` 启动独立 runner 子进程 | 高（冷启动 + 多轮） | 最强：全新上下文，不被撰写过程锚定 |
| `subagent` | 宿主平台派生独立 subagent 执行同一份审查 prompt | 中 | 较强：独立上下文窗口，共享宿主会话 |
| `self` | 产出方在同一上下文内按审查 prompt 逐条自查 | 近零 | 最弱：受撰写过程锚定，只能挡机械性缺漏 |

三档使用**同一份审查 prompt**，只有执行器不同。降档降低的是独立性，不是审查项。

`skipped` 不再是合法值。任何内容阶段都必须有 review 记录；最低档是 `self`。

内容 worker 在没有 `StageHandoff` 的独立调用中默认使用 `self`。只有当前请求或适用的项目级
指令明确要求本次或此类审查使用 `subagent` / `cross-agent` 时，才允许启用相应执行器。
仅有一般性授权或平台能力可用，不构成档位指定。

## 执行者能否真正完成审查

派发前由主控核实实际层级、资源和授权。`StageHandoff` 只记录已决定的方式，
不能授予子代理再次派生、启动 CLI 子进程或访问额外数据的权限。禁止派生的执行者接到
需要独立执行者的指令时，返回具体缺口和已完成的证据。不得悄悄改为自审、代签或绕过主控。
由主控按下方降档条件重新判断，不能合法完成的阶段保持阻塞。

## 档位派生规则

orchestrator 在写 `StageHandoff` 时派生档位，并写入 `Review Executor` 字段。派生输入是
`Assurance`、`Complexity`、`Risk Level` 与 `Review Runner Policy`——即现有的判定维度，
只是输出从「执行 / 跳过」改成「三档之一」。

按顺序求值，命中即停（唯一例外见规则 1b 行内说明）：

| # | 条件 | Review Executor |
|---|------|-----------------|
| 1 | Epic Plan 审查 | `cross-agent`（恒定强制） |
| 1b | 建模豁免审查 | `subagent` 起（详见下节，不适用 Complexity 降档）。**例外：规则 2 仍然覆盖它**——`Assurance = Strict` 时提升为 `cross-agent`，本条不构成"命中即停" |
| 2 | `Assurance = Strict` | `cross-agent`（**不可降档**） |
| 3 | `Risk Level = High` 且阶段 ∈ {`test-design-and-implementation`, `feature-implementation`} | `cross-agent` |
| 4 | `Complexity ∈ {Medium, Complex}` | `cross-agent` |
| 5 | `Complexity = Simple` | `subagent` |
| 6 | `Complexity = Trivial` | `self` |

再叠加授权约束：

- `Review Runner Policy = manual-only` 时不得使用 `cross-agent`。
  - 命中规则 3–4 的阶段：降为 `subagent`。
  - 命中规则 1（Epic Plan 审查）或规则 2（`Assurance = Strict`）：**不得降档**，必须停为
    `blocked:missing-cross-agent-authorization` 或升级给用户。
- `Worker Execution Policy = orchestrator-only` 时不得使用 `subagent`；该档降为 `self`。
- **宿主平台没有可用 subagent 时，Orchestrator 必须把 `Worker Execution Policy` 写成
  `orchestrator-only`**，再按上一条降档。不存在「policy 写 `subagent-allowed`、实际用 `self`」
  的第三条路径——机械校验只能看到 checkpoint 上的 policy 字段，看不到平台事实；留一条
  无记录的降档等于给任意降档开后门，脚本会直接拒绝这种组合。降级理由仍写进
  `StageResult.Review Downgrade Reason`。

**两条不可降档规则的理由**：`Assurance = Strict` 是用户显式索要最高保障强度，缺少授权时
静默降到 `subagent` 会交付一个名义上 Strict、实际上不是的 workflow——这比阻塞更糟。Epic
Plan 是整个编排的骨架，错误会传播到每个模块。两者遇到授权缺失都必须停下让用户裁决：
要么补授权，要么显式改用 Adaptive。

降档必须在 `StageResult.Review Downgrade Reason` 留痕，写明原始派生档位与实际档位。

### 建模豁免审查的档位特例

建模豁免审查**不按 Complexity 降档**，底线是 `subagent`；只有 subagent 本身不可用时才准
降到 `self`，且必须留全量清单。

理由：这是全流程唯一一处**审查者激励与发现问题直接对立**的审查。其它审查回答「我产出
的东西好不好」；这一条回答「我决定**不干活**是对的吗」——判定豁免成立可以省掉整个建模
阶段，而做判定和做审查的是同一个上下文。`subagent` 提供的「未被『我想跳过建模』这个推理
锚定的新上下文」正是本审查唯一需要的独立性，成本比 `cross-agent` 低一个量级。

同时它也不需要 `cross-agent`：输入极小（`clause` / `clause_source` / `rationale` /
`evidence` 四个字段 + 变更文件清单），任务是对照 `modeling-first` 跳过清单和
`references/anchors.md` 命名空间做**机械比对**，歧义低。豁免恰恰在改动最轻时才使用，
为它启动 `multi-agent-loop` 冷启动 + 多轮循环成本严重失配。

| 条件 | Review Executor |
|------|-----------------|
| `Assurance = Strict` | `cross-agent`（沿用规则 2，不可降档） |
| 其余 | `subagent` |
| subagent 不可用 | `self`，且**必须把逐条清单裁决原文写入 Decision Log**（不得写摘要），并记 `Review Downgrade Reason` |

「subagent 不可用」在 checkpoint 上只有一种表示：`Worker Execution Policy = orchestrator-only`。
宿主平台没有可用 subagent 时必须先把 policy 改写成 `orchestrator-only`（见上节），不得在
`subagent-allowed` 下直接落 `self`。此时走 `self` + 全量清单留痕。

Risk 从 Normal 升为 High 时，已完成的 test / impl 阶段若实际档位低于 `cross-agent`，
该阶段的审查记录失效，必须重审；内容产物是否仍可复用按 `guides/reuse.md` 单独判断。

## worker 独立调用时

worker skill 不经 orchestrator 被直接调用时，`StageHandoff` 不存在，因此没有
`Review Executor` 字段。此时按以下规则确定档位：

1. 当前请求或适用的项目级指令明确要求本次或此类审查使用 `subagent` / `cross-agent` 时，
   使用指定档位；一般性授权不构成指定。
2. 未明确指定时固定使用 `self`；不得根据 Complexity、Risk、平台能力或“更强保障”自行提档。
3. 明确指定的执行器不可用或不满足授权约束时，按上一节的降档 / 阻塞规则处理并留痕。
4. `self` 仍须使用同一份审查 prompt、逐条裁决 findings 并修复；默认自审不等于跳过审查。

## worker 侧执行契约

worker 收到 `Review Executor` 后：

1. 按本 skill 自己的 `prompts/*-review.md` 组织审查指令，不改写审查项。
2. `cross-agent` 档按 `multi-agent-loop` 协议执行；轮次、收敛、裁决、升级边界完全由
   `multi-agent-loop` 定义，本文件不复述，也不添加默认轮数。
   **角色归属**：此时 worker 自己就是 `multi-agent-loop` 协议里的 **controller**——被拉起的
   runner 子进程是 agent，worker 是指挥它的那一方。该协议加在 controller 头上的全部义务
   由 worker 承担：每轮读完 `agent-output.md` 必须逐条独立重评并写 `agent-judgment.md`
   （含 `propagation-check:` 与 `loop-decision:` 尾行），有真 Major 必须启动验证轮，且
   **不得写 `agent-status.txt`**（该文件由 runner 独占，审查结论写 `loop-decision:` 行）。
   注意术语区分：`multi-agent-loop` 的 controller ≠ 本 skill 的 orchestrator；`cross-agent`
   档下前者由 worker 扮演，与 orchestrator 无关。
3. `subagent` / `self` 档只跑单轮，逐条裁决后修复，修复完成即收敛。
4. 审查纪律对三档一致：审查基准仅限该 prompt「输入」节列出的材料；无法锚定到输入材料
   的发现一律按 `[Info]` 处理，不得据此触发修复或上游回退；修复不得超出被审查产物原有
   的 Scope / 需求 baseline。
5. 把审查结果写进 `StageResult` 的审查字段（见下节）。

## StageResult 审查字段（机械门禁的证据源）

orchestrator 不再亲自执行内容阶段审查，因此**唯一的审查证据来自 worker 自报**。
`StageResult` 必须包含：

```markdown
**Review Executor**: `<cross-agent | subagent | self>`
**Review Executor Derived**: `<orchestrator 派发的原始档位，或 self-derived>`
**Review Downgrade Reason**: `<none | 具体降级原因>`
**Review Result**: `<路径；cross-agent 写 .agent-loop/<task>/r<N>/agent-judgment.md，
subagent / self 写本 StageResult 自身路径 + `#审查记录`。一个阶段内有多次审查时（如
test-design-and-implementation 的场景审查 + 测试代码审查），多条路径用逗号连接且不含
空格——校验脚本按 `[^[:space:]]+` 匹配>`
```

orchestrator 读到 `StageResult` 后，把审查档位与路径抄进
`WorkflowCheckpoint.Review Results`，格式：

```
- `<checkpoint-key>`: <executor>:<review-result-path>
```

`$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-review-results.sh` 校验这个字段。

**可验证性声明（显式决策，不是疏漏）**：审查是否真的发生，从「orchestrator 亲自执行」
降级为「信任 worker 自报」。

脚本能拒绝的，仅限从 checkpoint 可判定的非法组合：

- 值格式不合法，或 executor 不是三档之一
- 同一 key 有重复条目，或 Stage Results 有 key 而 Review Results 缺条目
- 实际档位低于该阶段派生的最低档位（含 Complexity 下限、High Risk 抬升、Strict 抬升、
  豁免 `subagent` 下限、Epic Plan `cross-agent` 下限）
- `Review Runner Policy = manual-only` 却记了 `cross-agent`
- `Worker Execution Policy = orchestrator-only` 却记了 `subagent`
- **路径指向的文件不存在或为空**——多路径按逗号逐个校验，`#<锚点>` 片段先剥掉再 stat。
  相对路径以 `--repo-root`（默认 `$PWD`）为基准；空路径段与"只有锚点没有路径"（`self:#审查记录`）
  一律按畸形值拒绝，不得跳过。这条**部分**补上 `multi-agent-loop` judgment gate 的末轮漏检：
  该 gate 只在启动下一轮时触发，终止那一轮缺 judgment 循环内部无人报错；但脚本无从判断哪轮是
  末轮，转录时若把路径指向较早轮次的 judgment，末轮缺失仍检不出

脚本**不能**做的：打开 `StageResult` 校验四个审查字段是否齐全；判断
`Review Downgrade Reason` 是否属实；判断审查记录的**内容**是否真实（只验存在且非空，
写一行占位符照样通过）；校验 `self` 档要求的 Decision Log 全量清单是否真的写了。这些只能
靠 orchestrator 在转录时人工确认。接受这个下限是本设计的代价。

## 上游回退（`blocked-upstream`）

worker 内部审查发现的问题**不一定属于本阶段**。worker 无权跨 stage 回退——它不持有
checkpoint 状态，也不知道上游阶段的复用签名。分流规则：

| 发现指向 | worker 动作 |
|----------|------------|
| 本阶段产物 | 自行修复，循环收敛，`Status = done` |
| 上游产物 | 停止推进，`Status = blocked-upstream` |

`Status = blocked-upstream` 时必须同时写：

```markdown
**Upstream Blocker**: `<target-stage> + <reason>`
```

`<target-stage>` 取 Stage Registry 中的 stage key。orchestrator 读到后按下表回退，
不在当前阶段就地修复：

| 发起阶段 | 合法回退目标 |
|----------|-------------|
| `modeling` | `clarification` |
| `tech-spec` | `modeling` / `plan`（Epic）/ `clarification` |
| `test-design-and-implementation` | `tech-spec` / `modeling` |
| `feature-implementation` | `test-design-and-implementation` / `tech-spec` / `modeling` |

自动跨阶段回退前，主控按 [交付规则](delivery.md) 核对并登记共享返工预算。步骤 10 的交付
失败由主控按该规则路由，不能用本表扩大 worker 的回退权限。回退后，被回退阶段及受影响
下游的 `StageResult` 与 `Review Results` 失效，按 `guides/reuse.md` 重新计算输入签名。

## orchestrator 自有审查的执行

建模豁免审查与 Epic Plan 审查由 orchestrator 自己执行——它们审查的是编排层产物，没有
对应 worker 可以承接。

| 阶段 key | 审查 prompt | 被审查产物 | 默认 Executor | 失败回退到 |
|----------|------------|-----------|--------------|-----------|
| `exemption-review` | `prompts/exemption-review.md` | `WorkflowCheckpoint.modeling_exemption` | `subagent`（Strict 时 `cross-agent`） | 步骤 3（改走 `modeling-first` 实际建模） |
| `plan-review` | `prompts/plan-review.md` | `plan.md` | `cross-agent`（恒定） | 步骤 5（Plan） |

**编排层自有审查的 StageResult 要求**：`check-review-results.sh` 以
`WorkflowCheckpoint.Stage Results` 的 key 为唯一遍历源——**没有 Stage Results 条目的阶段，
它的档位下限完全不会被校验**。因此两项编排层审查都必须由 Orchestrator inline 产出对应
`StageResult` 并登记：

- 走豁免时 `modeling-first` 不被调用，Orchestrator 仍必须产出 `<module>/modeling` 的
  `StageResult`。缺它则豁免审查的 `subagent` 下限失效——而豁免审查恰恰是唯一没有下游能
  兜底的一条。
- Epic Plan 由 Orchestrator 产出，必须登记 `_workflow/plan` 的 `StageResult`（见
  `workflows/epic.md` 步骤 5）。缺它则 Plan Review 的 `cross-agent` 下限失效。

走 `cross-agent` 档时按 `multi-agent-loop` 协议执行：

| 字段 | 规定 |
|------|------|
| 角色 | **agent**（如需第二视角，另起独立 task-name） |
| Task-name 格式 | `<review-name>-<module>`。`<review-name>` 取审查本身的名字，不是被审查阶段的 stage key：worker 内部审查用 `modeling-review` / `spec-review` / `scenario-review` / `test-review` / `impl-review`，编排层自有审查用 `exemption-review` / `plan-review`。`<module>` 非 Epic 固定为 `single`，Epic 级步骤固定为 `_workflow`，Epic 模块步骤使用 plan 模块名。例：`spec-review-payment`、`impl-review-order`、`plan-review-_workflow` |
| Runner 默认优先级 | `opencode > claude > codex > crush` |

走 `subagent` / `self` 档时只跑单轮，orchestrator 逐条裁决后修复，修复完成即收敛。

这两项审查产出 Review Result 后，orchestrator 直接写入 `WorkflowCheckpoint.Review Results`，
key 分别为 `<module>/modeling` 与 `_workflow/plan`。`<module>` 按 `SKILL.md` 的通用代入规则
取值——非 Epic 为 `single`（即 `single/modeling`），Epic 场景建模是 Epic 级步骤，因此为
`_workflow/modeling`。

## 收敛后的 checkpoint 更新

内容阶段完成（含 worker 内部审查收敛）后，进入下一内容阶段之前，orchestrator 必须：

- 从 `StageResult` 抄取审查档位与路径，写入 `WorkflowCheckpoint.Review Results`
- 保存本阶段修复涉及的代码/文档改动
- 把本阶段新增的关键信息并入 `WorkflowCheckpoint.Context Summary`
- 更新并落盘 `Current Stage` / `Last Completed Stage` / `Artifact Index` / `Stage Results` / `Review Results`

下一阶段恢复上下文的优先级：

1. `WorkflowCheckpoint.Context Summary`
2. `WorkflowCheckpoint.Stage Results` 中登记的上游 `StageResult`
3. 上游 worker 产出的 artifact 文件
4. `StageResult.Review Result` 指向的审查记录（仅在需要理解上一次审查裁决理由时读取）

若下游阶段需要的关键信息未被 checkpoint / artifact 捕获，属于 Decision Log 质量问题：
回溯到产生该信息的阶段，从文件重建上下文并补写 `Context Summary`。
