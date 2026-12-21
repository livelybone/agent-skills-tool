---
name: feature-implementation-from-spec
description: 按已批准的规格与可执行测试实现功能，记录改前基线、最小改动与改后证据。缺少规格或只有诊断、测试、评审请求时不启动实现。
metadata:
  version: 0.3.0
  tags:
    - implementation
    - delivery
    - spec-driven
    - testing
---

# Feature Implementation From Spec

把批准后的 `TechnicalSpec` 和已实现测试落成生产级功能代码，并在交付前明确说明哪些能力已经实现、如何验证、是否仍有阻塞。

## 接手前

锁定规格版本、测试版本、目标仓库与工作区，核实本次可写范围。区分用户已有改动与本次改动，
不清理或覆盖无关文件。独立调用只交付约定实现和验证证据，不重新启动完整开发流程。
`StageHandoff` 约束审查方式，不授予派工、推送或发布权限。无法按指定方式审查时交还主控处理。

## 适用场景

- 已有 `TechnicalSpec`，且状态为 `Ready for test/design`（tech-spec-writing 的终态）
- 已有来自 `test-design-and-implementation` 的测试产物，状态为 `Ready for implementation`（即已完成 Red Run），需要把红测变绿
- 需要按既有规则、契约、状态变化和测试约束实现功能
- 需要交付可评审、可进入 CI 的 `DeliveredChange`

## 必须材料

- 批准后的 `TechnicalSpec`
- 已存在且可运行的范围内测试
- 相关 `docs/models/<scenario>/<name>.md`（若上游已通过 `modeling-first` 建模，或 spec 明确引用了这些模型约束）
- 可写入实现代码的项目仓库
- 至少一个可运行的本地验证入口（测试、typecheck、lint、build 中与本次改动相关的命令）

若 `TechnicalSpec` 仍是 `Blocked`、测试不存在、或关键模型约束缺失且会改变实现边界，本 skill 必须停止并写 `blocked-upstream` + `Upstream Blocker`，而不是自行猜测或自行调用上游 skill。

## 执行步骤

1. **检查实现前提**
    - 读取 `Goal / Scope / Non-Goals / Acceptance Signals / Rules / Interfaces / States / State Transitions / Non-Functional Constraints / Upstream Models / Blocking Questions / Open Questions`
    - 若 `Upstream Models` 非 `N/A`：按其列出的建模文件逐一读取，把不变量、派生关系、关系约束、状态机当作实现必须守住的约束（此处是实现阶段发现模型约束的单一真源，下游任何锚点覆盖都以此为准）
    - 确认 `TechnicalSpec.Status = Ready for test/design`，且本次消费的测试产物 `Status = Ready for implementation`
    - 确认本次要消费的测试真实存在、覆盖当前 spec 主路径与每个声明的功能域，且带 `Scenario ID` 与 `@scenario` / `@spec-ref` / `@upstream` 最小追溯
    - 以下四种情况一律**停止实现**并写 `Status: blocked-upstream` + `Upstream Blocker: <target-stage> + <reason>`；跨阶段回退由编排层执行，**不得自行调用上游 skill**（独立调用时直接告知用户）：
      - 测试缺少 `Scenario ID`、`@scenario`、`@spec-ref` 或 `@upstream` → `test-design-and-implementation`
      - 某个 spec 功能域没有对应的可执行测试 → `test-design-and-implementation`
      - 仍存在 `Blocking Questions`，或存在会改变实现语义的 spec 歧义 → `tech-spec`
      - spec、测试与模型之间存在矛盾 → 按矛盾根源选 `modeling` / `tech-spec` / `test-design-and-implementation`
   - 使用 `references/implementation-checklist.md` 的「实现前」一节做快速自检，确认以上每项均已落地

2. **记录 Baseline Test Run**
   - 在写实现代码前，先运行当前 spec 范围内的全部测试。固定版本、环境、命令、实际收集数量和跳过项。
     与上游 Red Run 的场景逐项对照。零用例、依赖错误、未收集或正常对照意外失败时先查原因，
     不把运行器错误当成功能缺口。缺少任一待实现行为的有效约束时交回测试阶段。
   - 记录失败项，并区分：
     - 属于当前 spec 范围的失败：这是本次必须消除的工作，不算预存在问题
     - 不属于当前 spec 范围的失败：记录为预存在问题，但不要顺手修 unrelated 问题
   - 若当前 spec 范围内的测试在 baseline 就全部通过（上游测试阶段应为 Red Run），停止实现并写 `blocked-upstream` + `Upstream Blocker: test-design-and-implementation + <reason>`：要么测试并未真正覆盖 spec 能力，要么该能力已在上一轮实现。不得在无红测约束的情况下继续

3. **锁定实现范围**
    - 从 spec 中提取本次必须交付的功能域、服务、组件或流程
    - 对照测试中的 `@scenario` / `@spec-ref` / `@upstream` 与模型中的 `upstream-ref`，确认每类能力的约束来源
    - 找出仍是 stub、`throw new Error('not implemented')` 或尚未覆盖的生产代码位置

4. **实现生产级代码**
   - 只修改当前 spec 范围内的实现代码
   - 保持外部契约稳定，除非 spec 明确要求变更
   - 不为了让测试变绿而改写已批准测试；若怀疑测试错误，停止并升级
   - 不允许以硬编码、临时分支或保留 stub 的方式宣称完成

5. **运行范围内验证**
   - 用与基线一致的命令和断言复测。确认每项目标从预期失败变为通过，正常对照仍通过，收集数量没有意外减少。
     仅在改动或新证据支持时重试。相同失败且无新证据时停下定位或报告阻塞。
   - 运行与改动相关的本地验证命令（如 typecheck / lint / build）
   - 确认本次范围内不再残留 stub、`not implemented` 或明显未落地的 spec 能力

6. **产出交付报告**
   - 使用 `assets/templates/delivered-change.md`
   - 输出 `Spec Completeness Matrix`：逐条列出 spec 的功能域、对应测试和实现状态
   - 更新**持久矩阵** `docs/coverage/<scenario>/<name>.md`（每个建模单元一个文件，跨增量累积；生命周期见 `../spec-driven-dev/guides/upstream-coverage.md`）：新增或更新本轮涉及的行，历史 `✅` 行原样结转，不为范围外锚点补 `NOT APPLICABLE`。该单元首次建立矩阵时必须枚举其全部锚点
   - 在 `DeliveredChange` 里输出 `Upstream Coverage Matrix` 的**增量视图**：只列本轮新增或变更的行，列与持久矩阵一致
   - 位置格式：`Test 位置` 用 `<file>:<Scenario ID>`，`Impl 位置` 用 `<file>:<symbol>`。行号在持久矩阵中会随无关编辑腐烂且脚本查不出来，只在确实无符号可指时才用
   - 若某条只能标记 `⚠️ NOT APPLICABLE + 理由`，理由必须属于 guide 允许的三类（元信息 / 非功能性约束 / 未来扩展）；"本轮不实现"不是合法理由——不涉及的锚点不该动它那一行
   - 本次改动触及某建模单元时，该单元矩阵里**结转的历史 `✅` 行**必须重新对照一遍，不能只看本轮新增的行

7. **审查交付**
   - 审查指令正文使用 `prompts/impl-review.md`，被审查对象是 `DeliveredChange` + 实现代码
   - 有 `StageHandoff` 时，执行器档位取其 `Review Executor`（`cross-agent` / `subagent` /
     `self`）。无 handoff 时，仅当当前请求或适用的项目级指令明确要求本次或此类审查使用
     `subagent` / `cross-agent` 才使用对应档位；否则默认 `self`，不得根据 Complexity、Risk
     或平台能力自行提档。具体规则见 `../spec-driven-dev/guides/review.md` 的「worker 独立调用时」
   - 三档共用同一份审查 prompt，降档只降低独立性，不减少审查项。`cross-agent` 档按
     `multi-agent-loop` 协议执行，轮次与收敛完全由该 skill 定义——**此时本 skill 就是该协议里的 controller**，被拉起的 runner 子进程是 agent；协议加在 controller 头上的义务（每轮写 `agent-judgment.md`、有真 Major 必须启动验证轮、不得写 runner 独占的 `agent-status.txt`）全部由本 skill 承担；`subagent` / `self` 档
     只跑单轮，逐条裁决后修复即收敛
   - 审查基准仅限 prompt「输入」节列出的材料；无法锚定到输入材料的发现按 `[Info]` 处理，
     不触发修复，也不作为回退理由
   - findings 分流：
     - 指向本次实现 → 自行修复后重新收敛
     - 指向测试语义 → 停止推进，`blocked-upstream` +
       `Upstream Blocker: test-design-and-implementation + <reason>`
     - 指向 spec 语义 → `Upstream Blocker: tech-spec + <reason>`
     - 指向模型语义 → `Upstream Blocker: modeling + <reason>`
   - **不得为了让审查通过而弱化测试或改写 spec 语义**
   - 在编排语境下，把实际档位、降级原因与审查记录路径写入 `StageResult`（字段定义见
     `../spec-driven-dev/templates/stage-result.md`）

8. **交棒下游**
   - 向评审或 CI 交付 `DeliveredChange`
   - review 的消费入口为 `DeliveredChange` 的 `Spec Completeness Matrix` / `Upstream Coverage Matrix (增量视图)` / `Carried-Forward Rows Rechecked` / `Validation` / `Blockers` 五节；这些节缺失或与实现/测试不对齐时，下游应当拒收并回退
   - CI 的机械校验对象是**持久矩阵** `docs/coverage/<scenario>/<name>.md`，不是 `DeliveredChange` 里的增量视图；增量视图中 `✅` / `⚠️ NOT APPLICABLE` 的行必须已写回对应持久矩阵
   - 若状态为 `Blocked`，明确指出阻塞原因与未完成项，不交付伪完成结果

实现交付记录中的 `Validation` 节记录实际执行的工程检查。用户目标、环境与实际结果交给
`validation` 单独判定，`Delivered` 本身不能证明业务验收、上线或真实账户可用。

## 产物与格式

### 主要产物

- **DeliveredChange**：使用 `assets/templates/delivered-change.md`
- **Production Code Changes**：项目中的实际实现代码

### 模板

模板单一真源：`assets/templates/delivered-change.md`

关键字段：

- `Source Spec`
- `Source Tests`
- `Source Models`
- `Baseline Failures`
- `Changed Files`
- `Spec Completeness Matrix`
- `Upstream Coverage Matrix`
- `Validation`
- `Blockers`
- `Unfinished Items`
- `Residual Risks`
- `Status: Delivered | Blocked`

Golden examples：见 `references/golden-examples.md`

### 验收标准

- 当前 spec 范围内的测试已从 baseline 失败变为通过
- 与本次改动相关的 typecheck / lint / build 等本地验证命令已全部通过；任一失败即不得标记 `Delivered`
- spec 中定义的每个功能域、服务或组件都有生产级实现，而非 stub
- spec 中定义的每个功能域、服务或组件都有真实的对应测试证据，而不是空列或占位符
- 实现未越界修改需求、技术文档或已批准测试的语义
- 相关模型锚点在 `Upstream Coverage Matrix` 中无遗漏
- `Status = Delivered` 时，没有当前 spec 范围内遗留的 `❌` 项
- `Status = Blocked` 时，阻塞原因和未完成项足以让上游知道该回退哪里修订

## 质量门槛

> 遵循全局上下文中的“代码质量基础规范”

### 本 skill 特定检查

- [ ] `TechnicalSpec.Status = Ready for test/design` 且测试产物 `Status = Ready for implementation`
- [ ] 已执行 Baseline Test Run，并区分范围内失败与无关失败
- [ ] 当前消费的测试带 `Scenario ID` 与 `@scenario` / `@spec-ref` / `@upstream` 最小追溯；若缺失，已停在 `blocked-upstream` + `Upstream Blocker: test-design-and-implementation + <reason>`
- [ ] 每个 spec 功能域都有对应的可执行测试；若缺失，已停在 `blocked-upstream` + `Upstream Blocker: test-design-and-implementation + <reason>`
- [ ] 若仍存在 `Blocking Questions` 或会改变实现语义的 spec 歧义，已停在 `blocked-upstream` + `Upstream Blocker: tech-spec + <reason>`
- [ ] 只修改当前 spec 范围内的实现代码，未擅自改写批准测试
- [ ] 每个 spec 功能域都有生产级实现，没有 stub 残留
- [ ] 每个相关模型锚点都在 `Upstream Coverage Matrix` 中被覆盖，并保留精确的 `Scenario ID`（或显式 `N/A`）与 `spec-ref`；若 `NOT APPLICABLE`，也必须写明对应的 `spec-ref`
- [ ] 本次相关验证命令（typecheck / lint / build 等）已运行且全部通过；任一失败阻止 `Delivered`
- [ ] 若遇到 spec / test / model 语义冲突，已停止并显式阻塞，而不是自行猜测
- [ ] 已按 handoff 或独立调用显式指定的档位执行；两者均未指定时默认 `self`；步骤 7 findings
      已逐条裁决，发生降档时已写明原因
- [ ] 审查发现指向测试 / spec / 模型语义时已停在 `blocked-upstream` + `Upstream Blocker`，未弱化测试或改写 spec 换取审查通过

## 验证方式

> 遵循全局上下文中的“验证方式通用流程”

### 本 skill 特定验证

1. 让阅读者回答：这次到底实现了哪些功能域、哪些没有实现？
2. 让阅读者回答：每个功能域分别由哪些测试和实现位置证明？
3. 让阅读者回答：baseline 中属于当前 spec 范围的失败是否都被消除？
4. 若存在模型约束，让阅读者回答：哪些锚点被覆盖、哪些是 `NOT APPLICABLE`，为什么？
5. 让阅读者回答：步骤 7 审查用了哪个档位、发现了什么、每条怎么裁决的？答不出说明审查被跳过或无记录
6. 若 1-5 中任一回答为否，说明当前交付仍不够清晰

## 不覆盖范围

- 不负责需求澄清、领域建模或技术文档编写
- 不负责测试设计；只消费已批准测试
- 不负责 coverage gate、mutation testing、branch protection 或 PR 流程
- 不负责以“改测试”替代实现，或以“改 spec”掩盖实现问题

## 覆盖声明

**v0.2.1**：worker 独立调用且未明确指定 `subagent` / `cross-agent` 时，步骤 7 默认使用
`self`；默认自审仍执行完整审查 prompt、findings 裁决与修复。

**v0.2.0**：新增步骤 7「审查交付」，审查 prompt 由 `spec-driven-dev` 迁入本 skill 的 `prompts/impl-review.md`（原步骤 7 的"触发独立审查最小条件"随之删除）；执行器档位取 `StageHandoff.Review Executor`。跨阶段回退统一改为 `blocked-upstream` + `Upstream Blocker`，本 skill 不再自行调用上游 skill。

## 引用资料

- `assets/templates/delivered-change.md` — 标准交付模板
- `references/implementation-checklist.md` — 实现前后检查清单
- `references/golden-examples.md` — `Delivered` / `Blocked` 示例
- `prompts/impl-review.md` — 步骤 7 的审查指令正文（三档共用）
- `../spec-driven-dev/guides/review.md` — Review Executor 三档语义、派生与降档规则的唯一真源
- `../spec-driven-dev/templates/stage-result.md` — 编排语境下审查字段与 `blocked-upstream` 的登记格式
- `../spec-driven-dev/guides/upstream-coverage.md` — `Upstream Coverage Matrix` 的权威结构、持久化生命周期与机械校验规则。权威结构是 6 列（`upstream 条目 / Scenario ID / spec-ref / Test 位置 / Impl 位置 / 状态`），持久矩阵按此结构写；本 skill 的 `DeliveredChange` 增量视图在其前多一列 `Coverage File`（增量会横跨多个建模单元，需逐行标明写回哪个矩阵文件），其余列与语义一致，`check-upstream-coverage.sh` 的校验跑的是持久矩阵
- `../spec-driven-dev/guides/upstream-ref.md` — `upstream-ref` / `@upstream` 的语法、锚点命名与各阶段落位方式
