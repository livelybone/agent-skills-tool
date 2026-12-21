# 正式编排的复杂度分级

只有[正式编排](../SKILL.md#编排契约)使用此表。复杂度参与选择审查方式，不规定内容必须由子代理生产。

本 guide 只回答“任务结构有多复杂”，并作为 Review Executor 档位派生的一个输入。风险是
另一维度，由 `guides/risk.md` 定义；档位派生规则的**唯一真源**是 `guides/review.md`，
本文件不重复定义。

复杂度不会改变阶段顺序；Interaction = Standard / Auto 也不会改变复杂度判定。

审查不可跳过——`skipped` 不是合法值。复杂度只决定用**哪一档执行器**审查：
`cross-agent`（独立子进程）、`subagent`（独立上下文）还是 `self`（同上下文自查）。三档
共用同一份审查 prompt，降档降低的是独立性，不是审查项。

## 不随复杂度变化的内容

- `modeling-first` 仍是硬前置，除非建模豁免已被批准
- 建模豁免审查只要走豁免就强制执行，档位不低于 `subagent`（**仅 Adaptive**；宿主无可用 subagent 时可降为 `self` 并留痕。Strict 下为 `cross-agent` 且不可降档）
- Epic 仍必须先产出并校验 `plan.md`
- Epic Plan Review 在任何模式和任何复杂度下都强制以 `cross-agent` 档执行
- Spec、Test、Implementation 内容阶段的顺序不变
- worker 自己定义的硬 gate、红测约束、baseline、验证命令不因复杂度降档
- 机械校验脚本始终执行
- High Risk 的 test / implementation 阶段始终使用 `cross-agent` 档
- Assurance = Strict 时所有阶段使用 `cross-agent` 档，且不可因缺少授权降档（必须阻塞或升级）
- 每个内容阶段都必须有审查记录；Red Run、baseline、测试、typecheck 与机械校验不因降档
  而跳过

## 复杂度对档位的贡献

Assurance = Adaptive 且未被更高优先级规则命中时：

| Complexity | Review Executor |
|------------|-----------------|
| Trivial | `self` |
| Simple | `subagent` |
| Medium | `cross-agent` |
| Complex | `cross-agent` |

完整求值顺序（含 Strict、High Risk、授权降档、豁免特例）见 `guides/review.md`。本表只在
那份规则表的第 4–6 条内生效，会被前面的条件覆盖。

判定存在相应结构复杂度证据时不得下调档位；不得仅因 runner 不可用而下调——runner 不可用
走 `guides/review.md` 的降档规则，且必须在 `StageResult.Review Downgrade Reason` 留痕。

## 留痕要求

- Decision Log 必须写明 Complexity、Risk 与派生出的档位。
- 降档时必须写明原始档位、实际档位与降级原因。
- `WorkflowCheckpoint.Review Results` 写成 `<checkpoint-key>: <executor>:<path>`。
- 下游暴露出本应由更高档位发现的问题时，复盘并调整 Complexity 判定。

## 各级别示例

- **Trivial**：局部小改动，不引入新规则或新状态。
- **Simple**：单模块、规则有限、边界清晰。
- **Medium**：多条规则、失败路径或状态变化互相作用。
- **Complex**：跨模块、多契约、多状态机，或大量相互作用的规则。

复杂度不得从风险反推。一个改动可以是 Trivial + High Risk（例如修改支付取整常量），也
可以是 Complex + Normal Risk（例如复杂但完全本地、可逆的编辑器交互）。

Scope 也不得从复杂度反推：`Complex` 描述结构复杂度，不蕴含 `Scope = Epic`。
`Scope = Single` + `Complexity = Complex` 是合法组合（例如跨多层、但拆不出第二个可独立
交付候选模块的改造）。`Complex` 里的“跨模块”指模块间契约相互作用，不等于 Epic gate 里
“可独立交付的候选模块”；候选模块的粒度定义与 Epic 判据的唯一真源都是 `SKILL.md` 的
Epic gate。

## Epic 说明

- 每个模块分别标记 `Trivial / Simple / Medium / Complex`。
- `plan.md` 的 Complexity 服务于模块级 Review Executor 档位派生；Risk 必须使用独立字段。
- 模块 Complexity 不改变 Epic 级 Plan Review 的 `cross-agent` 强制规则。
