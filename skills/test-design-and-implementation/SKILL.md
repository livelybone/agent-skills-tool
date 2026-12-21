---
name: test-design-and-implementation
description: 按规格设计场景、实现行为测试或为故障补回归测试。按请求停在场景或测试代码，不代改产品行为、配置 CI 或判定业务放行。
metadata:
  version: 0.3.0
  tags:
    - testing
    - scenario-design
    - test-implementation
    - spec-driven
---

# Test Design And Implementation

把批准后的 `TechnicalSpec` 转成可执行测试：先产出人类可读场景，再把场景落实为测试代码。

## 先选本次交付物

- **只要场景**。按用户给出的行为和边界，在对话中交付前提、输入、预期、依据、优先级与缺口。不要写文件、建桩或代称测试已通过。
- **已有行为的专项或回归测试**。用已确认契约或复现样本作依据，沿用项目测试入口。
  用一个合理的错误实现或改前失败证明断言有区分力。当前已实现的行为可以通过，不为制造红测破坏正确代码。
  如不能验证区分力就说明。此路径不签发下一开发阶段的就绪结论。
- **新行为的正式测试交接**。有 `StageHandoff` 或要求按批准规格建立实现前约束时，遵守下方全部要求。
  禁止派工的执行者不得把审查档位当作派工许可，缺少必要的独立审查时报告阻塞。

预期从独立的规则、固定样例或人工可核算的结果得到，不用被测函数生成预期。
例如“满 3 件打折”，同时验证 2、3 件和折后金额，检查把 `>=` 写成 `>` 时是否会失败。

## 适用场景

- 已有 `TechnicalSpec`，需要生成测试场景并实现测试代码
- 需要把关键业务规则、状态转换和危险边界转成可执行行为测试
- 需要为 `feature-implementation-from-spec` 提供已存在的测试约束
- 需要在功能实现前先建立红色测试约束（red-first）

## 必须材料

- 批准后的 `TechnicalSpec`
- 若 `TechnicalSpec` 的 `Upstream Models` 非 `N/A`：列出的全部建模文件
- 可写入测试文件的项目代码仓库
- 可解析的测试运行环境（已有测试框架或现有测试约定）
- 若被测模块不存在，只有允许写入该位置时才能创建最小 implementation stub

若 `TechnicalSpec` 仍是 `Blocked`，本 skill 可以产出 `Blocked` 的场景稿以记录当前可见测试边界，但不得继续实现测试或执行 Red Run。

## 执行步骤

1. **检查 spec 就绪度**
   - 读取 `Goal / Scope / Non-Goals / Acceptance Signals / Rules / Interfaces / States / State Transitions / Non-Functional Constraints / Blocking Questions / Open Questions`
   - 若 `Upstream Models` 非 `N/A`：一并读取列出的建模文件，把其中的不变量、派生关系、关系约束和状态机当作测试设计上游输入
   - 若 `TechnicalSpec` 已是 `Blocked`：只允许产出 `Blocked` 场景稿，记录当前可见测试边界，然后交回 `tech-spec-writing` 阶段
   - 若缺少会改变测试设计的关键信息：停止并交回 `tech-spec-writing` 阶段
   - **交回的方式取决于调用语境**：编排语境下写 `StageResult.Status = blocked-upstream` + `Upstream Blocker: tech-spec + <reason>`，由编排层执行跨阶段回退，本 skill 不得自行调用 `tech-spec-writing`；独立调用时直接告知用户需先修 spec

2. **生成测试场景**
    - 用 `assets/templates/test-scenarios.md` 产出人类可读场景
    - 场景优先级遵循：`CONTRACT > INTEGRATION > PROPERTY > UNIT`
    - 上面是**测试形态优先级**；`references/test-checklist.md` 中的是**信息采集优先级**，两者用途不同
    - 每个保留场景都必须带最小追溯：`spec-ref` + `upstream-ref`
    - `upstream-ref` 的语法、`N/A` 规则和合法路径以 `../spec-driven-dev/guides/upstream-ref.md` 为唯一权威；测试阶段只负责按该规范落位，不在本 skill 内重定义
    - 至少覆盖：
     - 外部契约、权限边界、错误语义（若 spec 的 `Interfaces` 中存在）
     - 主要业务流程
     - 关键业务规则
     - 危险边界案例（**限下方定义的作用域内**，作用域外不要求）
     - 失败案例
     - 状态转换（若存在）
     - 非功能约束对应的可测试行为（若 spec 中存在）
     - `Acceptance Signals`
   - 从 `Rules`、`States`、`State Transitions` 以及 `Upstream Models`（若存在）系统推导边界与失败案例，不要只复述 spec 已经写出的示例；其中「边界」的推导范围同样受下方作用域限定
   - 危险边界的检查**作用域**是：每条会产生**副作用**的 `Rule`、每个有输入约束的 `Interface`。副作用指改变持久化状态、发出外部调用或事件、更新缓存、产生资金/权限效果；纯计算、纯读取、纯格式化不算
   - 对作用域内的每一项过一遍这 5 类——空值/缺失值、边界值、非法状态、权限边界、并发或重入（含幂等：接口可能被重试时，重复执行是否等价于执行一次）
   - **不适用的类别写明「不适用 + 一句理由」，不产出场景**。5 类不是必须凑齐的清单：只读查询没有并发写入风险、无状态实体没有非法状态，这些直接记不适用。静默略过和硬凑场景同样不可接受
   - 若 `Upstream Models` 存在不变量、派生关系或关系约束，至少保留对应的 `[PROPERTY]`、`[UNIT]` 或行为场景来保护这些语义
   - 主场景生成后，再做一轮 expansion pass：对照 `TechnicalSpec`、已生成场景，以及仓库中已存在的相关测试/实现（若存在），补出仍未覆盖的高价值场景
   - expansion pass 只补真实高风险缺口：遗漏的边界案例、契约风险、不变量或派生关系违规、并发或幂等性问题
   - 每个新增候选都必须能说明“不测试会有什么具体业务风险”；过不了 overtest 过滤的候选不保留

3. **审查测试场景**
    - 审查指令正文使用 `prompts/scenario-review.md`，被审查对象是当前场景列表
    - 有 `StageHandoff` 时，执行器档位取其 `Review Executor`（`cross-agent` / `subagent` /
      `self`）。无 handoff 时，仅当当前请求或适用的项目级指令明确要求本次或此类审查使用
      `subagent` / `cross-agent` 才使用对应档位；否则默认 `self`，不得根据 Complexity、Risk
      或平台能力自行提档。具体规则见 `../spec-driven-dev/guides/review.md` 的「worker 独立调用时」。
      本步骤与步骤 7 使用**同一档位**
    - 三档共用同一份审查 prompt，降档只降低独立性，不减少审查项。`cross-agent` 档按
      `multi-agent-loop` 协议执行，轮次与收敛完全由该 skill 定义——**此时本 skill 就是该协议里的 controller**，被拉起的 runner 子进程是 agent；协议加在 controller 头上的义务（每轮写 `agent-judgment.md`、有真 Major 必须启动验证轮、不得写 runner 独占的 `agent-status.txt`）全部由本 skill 承担；`subagent` / `self` 档
      只跑单轮，逐条裁决后修复即收敛
    - 审查范围同时覆盖主场景和 expansion pass 补出的场景
    - 必查项：主流程、失败路径、危险边界是否遗漏；`[CRITICAL]` 标记是否合理；`CONTRACT / INTEGRATION / PROPERTY / UNIT` 类型是否合理；每个场景的 `upstream-ref` 是否真实且必要；是否越出 `TechnicalSpec` 或 `Upstream Models`；是否包含 overtest 场景；新增场景是否能说明不测试的具体业务风险
    - 若发现会改变测试边界的问题（spec 语义缺口）：停止推进，按 `blocked-upstream` 上报，
      `Upstream Blocker` 写 `tech-spec + <reason>`；不得自行改写 spec，也不得跨阶段自行回退
    - 若只是场景质量问题：先修场景并完成 findings 裁决，再进入测试实现

4. **过滤过度测试**
   - 删除以下场景：
      - 私有辅助函数测试
      - 实现细节耦合
      - 琐碎逻辑
      - 脆弱快照
      - 重复案例
   - **第一步（可核对，只用来筛出候选）**：删除该场景后，是否有任何 `spec-ref` 条目或 `upstream-ref` 锚点因此失去追溯？**失去 → 立即保留，不再考虑**；没有失去 → 进入第二步，**不得据此直接删除**
   - **第二步（决定是否删除）**：删掉它后是否还有真实业务风险未覆盖？若还有未覆盖的风险则保留
   - 两步顺序不可颠倒。追溯判据是**必要不充分**的：`spec-ref` 以章节为单位，同一章节下可以有多个场景各自守护不同规则——「删掉不断链」只说明它不是该章节的唯一入口，不说明它守护的风险已被别人覆盖
   - 本步骤是**净收缩**步骤，不得在此新增场景。发现缺口时回步骤 2 补场景，**补完必须重新执行步骤 3 场景审查**，再回到本步骤

5. **建立 implementation stub（如需要）**
    - 只在确有导入需要且写入已获准时创建 stub。只准改测试时优先使用已有公开入口，仍缺入口就报告阻塞，不碰生产文件。
    - stub 只保证 import 可解析和公开签名正确
    - stub 的公开契约必须与当前 spec 一致：导出的函数、类、类型、参数和返回类型都不能先行偏离
    - stub 中不得写任何业务逻辑，函数体统一 `throw new Error('not implemented')`
    - 可以补齐类型定义帮助测试通过类型检查，但不得借此提前实现行为
    - stub 内禁止条件逻辑、硬编码返回值、状态初始化、真实副作用或任何会让测试提前变绿的代码
    - 判断标准：如果删掉某段代码不影响 import 和类型解析，那它不属于 stub

6. **实现测试代码**
    - 把全部 `[CRITICAL]` 场景和主要业务场景落实为行为测试
    - 凡是因 `Interfaces`、错误语义、权限边界或 `Non-Functional Constraints` 被保留的必测场景，也必须落实为可执行测试
    - 测试类型严格跟随场景上的 `CONTRACT / INTEGRATION / PROPERTY / UNIT` 标记，不在实现阶段二次改判；若发现标记不合理，应回到场景修订
    - 测试文件位置和命名优先跟随仓库现有模式；若仓库没有现成约定，按 `references/repo-structure.md` 放置和命名
    - 测试应断言输入到输出/副作用，不断言内部状态存放位置
    - 每个场景都要有唯一 `Scenario ID`
    - 每个测试都要带最小追溯注释：`@scenario <Scenario ID>` + `@spec-ref <section>` + `@upstream <doc>#<anchor>`
    - 若场景的 `upstream-ref` 为 `N/A + <reason>`，测试也必须同步写出同样的 `@upstream N/A + <reason>`，不要静默省略
    - 禁止用 `skip` / `todo` / `xit` / `xtest` 代替未实现测试；测试必须形成真实的红色约束
    - 禁止用弱断言占位，例如只断言“不抛错”、`expect(true).toBe(true)`、或只验证导出/文件存在
    - 若发现测试翻译错误，可以修测试；但不得仅为了让测试变绿而削弱断言或改写已批准场景语义

7. **审查测试代码**
    - 审查指令正文使用 `prompts/test-review.md`，被审查对象是当前测试文件
    - 执行器档位与步骤 3 相同；三档共用同一份 prompt、降档只降独立性、`subagent` /
      `self` 档单轮收敛，均同步骤 3。档位选择与降档规则的真源是
      `../spec-driven-dev/guides/review.md`
    - 审查目标是检查 `Test Scenarios -> Executable Tests` 的翻译是否完整、准确，并识别追溯断链、缺测、断言不完整、越界测试和 overtest
    - 必查项：每个测试的 `@scenario`、`@spec-ref`、`@upstream` 三元组是否存在且合法；是否与对应场景一致；每个场景是否都有对应测试；`[CRITICAL]` 场景的关键断言是否完整；测试是否越出场景边界；是否存在实现细节耦合或低价值冗余
    - 若发现问题会改变场景边界：回到步骤 2 修订场景，并重新执行步骤 3 场景审查
    - 若发现问题指向 spec 语义缺口：停止推进，`blocked-upstream` +
      `Upstream Blocker: tech-spec + <reason>`
    - 若只是测试翻译质量问题：先修测试并完成 findings 裁决，再进入 Red Run

8. **执行 Red Run，依结果判定就绪**
    - 场景和测试代码审查完成后，先为每个场景标注预期红或绿，再运行本次新增或修改的测试。审查不能代替执行。
    - 每项待实现行为都要有对应测试因该能力缺失而失败。已有行为的正常对照应通过。
      空跑、跳过、导入失败、语法错误、无关环境异常和只断言桩会抛错都不算有效红测。
    - 出现意外结果，先核对行为是否已实现、断言是否能区分错误、测试是否真正被收集。
      修正测试自身问题后重跑，不能篡改预期来制造失败。若所有目标已经满足或仍缺有效证据，保留记录并交回调用方。
    - 只有待实现行为有有效红测且没有未解释的异常时才写 `Ready for implementation`，否则写 `Blocked`。

9. **交棒下游**
    - 把可执行测试套件交给功能实现阶段
    - **交接就绪度自检**（原先由编排级 Test Review 承担，现内聚到本步骤）：确认下游
      `feature-implementation-from-spec` 无需猜测即可回答三个问题——
      ① 本次必须实现的功能域清单是什么；② 每个功能域由哪些测试约束；③ 每个测试失败对应
      哪个 spec 章节 / upstream 锚点
    - 逐项排除会迫使下游猜测的遗漏：stub 的公开签名与 spec 不一致、存在无测试覆盖的功能
      域、`upstream-ref` 写了 `N/A` 但理由站不住
    - 任一项不成立时不得宣告完成：属于本阶段的补齐后重跑步骤 7–8，属于 spec 的按
      `blocked-upstream` 上报
    - 在编排语境下，把步骤 3 / 7 的实际档位、派生档位、降级原因与审查记录路径（即
      `Review Executor` / `Review Executor Derived` / `Review Downgrade Reason` /
      `Review Result` 四个字段）写入 `StageResult`
      （字段定义见 `../spec-driven-dev/templates/stage-result.md`）。两次审查合并登记为
      **一条** `StageResult` 记录（编排层按内容阶段 key 配对，本阶段只有一个 key）：
      `Review Executor` 写两次共用的档位；`Review Result` 写两条路径，用**逗号**连接且
      **不含空格**（编排层的 `check-review-results.sh` 按 `[^[:space:]]+` 校验，带空格会被拒），
      例如 `.agent-loop/scenario-review-<module>/r2/agent-judgment.md,.agent-loop/test-review-<module>/r1/agent-judgment.md`

## 产物与格式

### 主要产物

- **Test Scenarios**：使用 `assets/templates/test-scenarios.md`
- **Executable Test Suite**：项目中的实际测试文件

### 模板

模板单一真源：`assets/templates/test-scenarios.md`

关键字段：

- `Source Spec`
- `Scenario List`
- `Coverage Notes`
- `Filtered Out`
- `Status: Ready for implementation | Blocked`

Golden examples：见 `references/golden-examples.md`

### 场景格式

```markdown
[S-1][CRITICAL][INTEGRATION] 用户执行操作
→ 系统行为
↑ spec-ref: Acceptance Signals, Rules, State Transitions
↑ upstream-ref: domain/order.md#Invariant.Order.3
```

`spec-ref` 用来指向 `TechnicalSpec` 中的来源章节，保持场景到 spec 的最小追溯。每个场景必须带唯一 `Scenario ID`（如 `S-1`、`S-2`）。

`upstream-ref` 用来追溯对应的上游建模锚点；语法、路径约束和 `N/A` 规则见 `../spec-driven-dev/guides/upstream-ref.md`。

场景正文必须保持人类可读的行为描述，写“用户执行什么 -> 系统表现什么”，不要退化成测试函数名、suite 名或内部调用序列。

### 标记规则

- 每个保留场景都必须带测试类型标记：`[CONTRACT]`、`[INTEGRATION]`、`[PROPERTY]`，必要时 `[UNIT]`
- `[CONTRACT]`：API 响应结构、错误码、权限拒绝、对外承诺等外部契约
- `[INTEGRATION]`：主业务流程、跨模块协作、关键状态变化等行为路径
- `[PROPERTY]`：不变量、派生关系、任意输入下都应成立的规则
- `[UNIT]`：无法在更高层行为测试中稳定表达的单一规则或孤立验证
- 测试类型选择优先级：`CONTRACT > INTEGRATION > PROPERTY > UNIT`
- 高风险场景额外标 `[CRITICAL]`；默认重点判断五类风险：contract、money、permission、state transition、data integrity

### 验收标准

> 本节只陈述 outcome（"完成"的语义）；可核对的清单项见下方 `质量门槛`。

- `Status = Ready for implementation` 时：下游看到场景和测试后，能直接开始功能实现
- `Status = Blocked` 时说明失败阶段和原因。上游规格阻塞时只出场景稿，执行后才发现的阻塞保留实际测试和运行记录。
- 仅有 stub、仅验证导出存在、或仅有场景稿而无测试，不算完成
- 产物不依赖实现细节或私有 helper

## 质量门槛

> 遵循全局上下文中的“代码质量基础规范”

### 本 skill 特定检查

- [ ] `TechnicalSpec` 为 `Ready for test/design`，或当前产物明确走 `Blocked` 分支
- [ ] 场景覆盖 `Acceptance Signals`、主流程、关键规则和危险边界
- [ ] 已系统检查失败案例与危险边界，而不是只复述 spec 示例
- [ ] 若 `Interfaces` 中存在外部契约、权限或错误语义，至少有一个 `[CONTRACT]` 场景
- [ ] 若 `Non-Functional Constraints` 中存在可测试行为，相应场景已覆盖
- [ ] 若 `Upstream Models` 非 `N/A`，其中关键不变量、派生关系或关系约束已有对应场景
- [ ] 已按 handoff 或独立调用显式指定的档位执行；两者均未指定时默认 `self`；场景审查
      findings 已裁决
- [ ] 每个保留场景都有 `Scenario ID` 和 `spec-ref`
- [ ] 每个保留场景都有合法的 `upstream-ref`，或显式写出 `N/A + 具体理由`
- [ ] 每个保留场景都已落实为可执行测试，或当前产物明确处于 `Blocked` 分支
- [ ] 每个实现的测试都带 `@scenario`、`@spec-ref`、`@upstream` 最小追溯
- [ ] 测试文件位置和命名符合仓库现有约定，或符合 `references/repo-structure.md`
- [ ] 已按同一档位完成测试代码审查，findings 已裁决
- [ ] 交接就绪度自检三问均可回答，无迫使下游猜测的遗漏
- [ ] 不存在 `skip` / `todo` / `xit` / `xtest`、弱断言或仅验证导出的占位测试
- [ ] 已过滤过度测试场景
- [ ] 测试行为而非内部实现
- [ ] stub 中无业务逻辑、无硬编码返回值、无条件分支、无真实副作用
- [ ] 规格阻塞时停在场景，执行受阻时保留证据，不提前签发就绪结论
- [ ] 审查发现指向 spec 语义缺口时，已停在 `blocked-upstream` 并写出 `Upstream Blocker: tech-spec + <reason>`，未自行改写 spec、未跨阶段自行回退
- [ ] `Ready for implementation` 时已执行 Red Run，且失败原因符合预期

## 验证方式

> 遵循全局上下文中的“验证方式通用流程”

### 本 skill 特定验证

1. 让阅读者回答：哪些场景最重要、哪些是危险边界？
2. 让阅读者回答：测试在保护哪些业务规则、验收信号和非功能约束？
3. 让阅读者回答：每个高风险场景分别由哪些测试保护，这些测试的 `@scenario` / `@spec-ref` / `@upstream` 是否能串起完整追溯链？
4. 若 `Status = Ready for implementation`，运行本次新增测试，确认它们因未实现而失败，而非因测试本身损坏而失败
5. 若 `Status = Blocked`，确认保留阻塞原因、已完成部分和未验证项，未越过阻塞阶段
6. 若 `Status = blocked-upstream`，确认 `Upstream Blocker` 指明了目标阶段与具体理由，且本阶段没有为绕开该阻塞而改写 spec 或弱化场景
7. 若 1-6 中任一回答为否，说明场景或测试仍不够清晰

## 不覆盖范围

- 不负责需求澄清或技术文档编写
- 不负责功能实现代码
- 不负责覆盖率、变异测试、CI 或 branch protection
- 不负责为了通过测试而修改 `TechnicalSpec` 语义

## 覆盖声明

**v0.2.1**：worker 独立调用且未明确指定 `subagent` / `cross-agent` 时，步骤 3 / 7 默认使用
`self`；两次默认自审仍分别执行完整 prompt、findings 裁决与修复。

**v0.2.0**：步骤 3 / 7 的两项审查改为按 `StageHandoff.Review Executor` 档位执行（`cross-agent` / `subagent` / `self` 三档共用同一份 prompt），两次审查合并登记为一条 `StageResult`；危险边界检查引入**作用域**限定（副作用 `Rule` + 有输入约束的 `Interface`），过滤步骤改为追溯判据只筛候选、风险判断决定删除的两步法；跨阶段回退统一改为 `blocked-upstream` + `Upstream Blocker`。

## 引用资料

- `assets/templates/test-scenarios.md` — 标准场景模板
- `prompts/scenario-review.md` — 步骤 3 场景审查指令正文（三档共用）
- `prompts/test-review.md` — 步骤 7 测试代码审查指令正文（三档共用）
- `../spec-driven-dev/guides/review.md` — Review Executor 三档语义、派生与降档规则的唯一真源
- `../spec-driven-dev/templates/stage-result.md` — 编排语境下审查字段与 `blocked-upstream` 的登记格式
- `../spec-driven-dev/guides/upstream-ref.md` — `upstream-ref` 语法与落位规范
- `references/repo-structure.md` — 测试文件位置与命名约定
- `references/test-checklist.md` — 场景生成与测试实现清单
- `references/golden-examples.md` — `Ready` / `Blocked` 示例
