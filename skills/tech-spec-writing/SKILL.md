---
name: tech-spec-writing
description: 把已澄清的需求或领域模型写成可测试的技术规格，给出规则、接口、状态和验收条件。只讨论方向或已有规格待实现时不重写。
metadata:
  version: 0.4.0
  tags:
    - spec
    - design
    - architecture
    - handoff
---

# 写出可检验的技术规格

沿用当前模块的需求、已确认模型和外部契约。先核对现有行为与目标的差异。
只写本次要定的约定。用户只要方案比较或一段接口说明时按要求回答，不推进到测试或实现。

## 确定边界

- 用一个正常例和最能暴露分歧的反例核对核心规则。把适用的权限、错误语义、非法转换和兼容要求写到相关接口旁。
- 沿用验收编号和来源。读者应能从初始条件、动作和独立可观察的结果判断是否满足要求。
  不用实现自己的输出来定义正确，也不把未经确认的建议写成验收条件。
- 涉及新的实体归属、状态或推导关系，先用 `modeling-first` 补齐相关语义。既有定义可复用时只引用差异。
  涉及 Epic 时只覆盖分配给本模块的职责，指出跨模块依赖及契约归属。
- 核心语义、权限或外部契约未定时说明影响并提出决定性问题。可逆且不改变结果的细节可列为假设。

## 正式交接

要求 `TechnicalSpec` 时用[规格模板](assets/templates/technical-spec.md)。写明输入版本、模块范围与非目标、
规则来源、接口及验收信号。引用模型时保留有效的 `upstream-ref` 锚点。
确无新领域信息且无模型时在 `Upstream Models` 写 `N/A` 并说明理由。需要建模但缺少模型时保持阻塞。
仅在测试和实现无需猜测关键约定时标 `Ready for test/design`。其余标 `Blocked` 并列出原因。

按[规格审查](prompts/spec-review.md)复核。独立调用默认自查。收到 `StageHandoff` 时遵守其 `Review Executor`
和同级 `spec-driven-dev/guides/review.md`，主控负责获准的独立审查。交接不授予派工权。
在 `StageResult` 记录审查证据和未决项，缺强制审查不能签发通过。

本规格内的问题修正并复核。上游错误写 `blocked-upstream` 和 `Upstream Blocker`，
按需求、建模、模块边界分别指向 `clarification`、`modeling`、`plan` 并附依据。

需要排查歧义时看[反例](references/spec-checklist.md)。完整产物见[示例](references/golden-examples.md)。
