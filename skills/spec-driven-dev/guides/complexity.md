# 复杂度分级标准

本 guide 只回答“任务结构有多复杂，以及在 Assurance = Adaptive 时是否值得启动独立
Review runner”。风险是另一维度，由 `guides/risk.md` 定义。

复杂度不会改变 13 步顺序；Interaction = Standard / Auto 也不会改变复杂度判定。
Review Decision Gate 不可跳过，必须记录为 `executed` 或
`skipped:<complexity + risk + reason>`。

Assurance = Strict 时所有 Review 强制执行，不使用本表跳过。Assurance = Adaptive 时先按
本表判断，再叠加 Risk 规则；High Risk 的 Test Review 与 Implementation Review 即使
Complexity = Trivial / Simple 也不可跳过。

## 不随复杂度变化的内容

- `modeling-first` 仍是硬前置，除非建模豁免已被批准
- 建模豁免审查只要走豁免就强制执行
- Epic 仍必须先产出并校验 `plan.md`
- Epic Plan Review 在任何模式和任何复杂度下都强制执行
- Spec、Test、Implementation 内容阶段的顺序不变
- worker 自己定义的硬 gate、红测约束、baseline、验证命令不因复杂度跳过
- 机械校验脚本始终执行
- High Risk 的 Test Review 与 Implementation Review 始终执行
- Assurance = Strict 的所有 Review 始终执行

## Adaptive Assurance 下 Review 阶段的触发规则

| Review 阶段 | Trivial | Simple | Medium | Complex |
|------|---------|--------|--------|---------|
| Modeling Review | 可跳过 | 可选 | 建议执行 | 强烈建议执行 |
| Modeling Exemption Review | 强制执行 | 强制执行 | 强制执行 | 强制执行 |
| Plan Review（Epic） | N/A | N/A | 强制执行 | 强制执行 |
| Spec Review | 可跳过 | 可选 | 建议执行 | 强烈建议执行 |
| Test Review | 可跳过 | 可选 | 建议执行 | 强烈建议执行 |
| Implementation Review | 可跳过 | 可选 | 建议执行 | 强烈建议执行 |

“建议执行 / 强烈建议执行”在 Controller 判定存在相应结构复杂度证据时视为必须执行；
不得仅因 runner 不可用而选择跳过。

## 跳过条件与留痕

- 跳过只表示不启动 `multi-agent-loop`；人工或 Controller 快速确认仍须完成。
- Auto 下由 Controller 自主确认并留痕，不等待用户；Standard 下按人工 gate 处理。
- `Review Runner Policy = manual-only` 不自动构成合法跳过理由。
- Decision Log 必须写明 Complexity、Risk 与具体理由。
- `WorkflowCheckpoint.Review Results` 写成
  `<checkpoint-key>: skipped:<complexity + risk + reason>`。
- Red Run、baseline、测试、typecheck 与机械校验不因 Review skip 而跳过。
- 下游暴露出本应由独立 Review 发现的问题时，复盘并调整 Complexity 判定。

## 各级别示例

- **Trivial**：局部小改动，不引入新规则或新状态。
- **Simple**：单模块、规则有限、边界清晰。
- **Medium**：多条规则、失败路径或状态变化互相作用。
- **Complex**：跨模块、多契约、多状态机，或大量相互作用的规则。

复杂度不得从风险反推。一个改动可以是 Trivial + High Risk（例如修改支付取整常量），也
可以是 Complex + Normal Risk（例如复杂但完全本地、可逆的编辑器交互）。

## Epic 说明

- 每个模块分别标记 `Trivial / Simple / Medium / Complex`。
- `plan.md` 的 Complexity 服务于模块级 Review 判断；Risk 必须使用独立字段。
- 模块 Complexity 不改变 Epic 级 Plan Review 强制规则。
