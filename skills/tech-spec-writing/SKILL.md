---
name: tech-spec-writing
description: 把已澄清的需求或领域模型写成可测试的技术规格，给出规则、接口、状态和验收条件。只讨论方向或已有规格待实现时不重写。
metadata:
  version: 0.3.0
  tags:
    - spec
    - design
    - architecture
    - handoff
---

# Tech Spec Writing

把完整需求和前置 handoff contract 翻译成可执行的 `TechnicalSpec`，让下游测试设计和功能实现不再靠口头理解推进。

## 适用场景

- 已有完整需求或 `ClarifiedRequirement`，需要转成技术文档
- 已有 `modeling-first` 产物，需要把领域模型落成模块级技术规格
- 已有 Epic plan，需要在模块边界内写出单模块 `TechnicalSpec`
- 需要为后续 `test-design-and-implementation` 或 `feature-implementation-from-spec` 提供统一输入

## 先确定交付边界

只要方案建议时在对话中给出设计与取舍，注明未确认项。正式规格按下列步骤生成。
两者都不启动测试开发或实施。只读时不创建文件或启动写入型审查工具。
在编排中沿用指定的模块、基线和审查要求。缺少必要权限就交回主控，不私下降档。

## 必须材料

- 以下任一输入形态：
  - 完整需求 + 可选的相关 `docs/models/<scenario>/<name>.md`
  - `ClarifiedRequirement` + 可选的相关 `docs/models/<scenario>/<name>.md`
  - 来自 `spec-driven-dev` 的 handoff contract：`requirement baseline + optional models + optional plan + optional review notes`
- 若需求属于 Epic 中的某个模块：该模块对应的边界描述或 `plan` 条目
- 现有约束：接口边界、权限规则、性能/合规要求、兼容性要求（如有）

若没有模型而需求又引入新领域信息，本 skill 应停止并要求先完成 `modeling-first`。

## 执行步骤

1. **确认输入边界**
   - 确认本次 spec 对应的是单模块还是单一功能片段
   - 若上游有 `plan`，必须先锁定当前模块边界，禁止越界扩写其他模块职责

2. **抽取规格骨架**
   - 从 requirement baseline / `ClarifiedRequirement` 中提取：`goal / scope / constraints / acceptance signals`
   - 从模型中提取：`rules / derivations / invariants / states / transitions / process constraints`
   - 从 `plan` 中提取：模块边界和上游/下游契约
   - 沿用需求中的验收编号。每个关键结果都能追到来源、触发条件、外部可观察表现和判定办法。
     标明依赖版本、失败时允许留下的状态及兼容边界，仅填写适用项。
     例如“重复导入不增加记录”应说明按什么判重、再次请求返回什么、怎样观察记录数，不能自行发明判重键。

3. **写出 `TechnicalSpec`**
   - 用模板 `assets/templates/technical-spec.md`
   - 只写下游执行所需的行为与契约，不写实现代码或测试细节
   - 若模块涉及状态机或流程，显式写 `States` / `State Transitions`
   - 若提供了上游建模产物，就把其中的规则、状态和约束吸收到 `TechnicalSpec`；若没有，也可基于现有 requirement baseline / ClarifiedRequirement / plan 正常写 spec

4. **处理缺口**
   - 能被更保守解释消化的歧义：在 `Assumptions` 中记录
   - 会改变模块边界、核心规则或外部契约的歧义：写入 `Blocking Questions`，状态标记为 `Blocked`
   - 不阻塞的遗留问题：写入 `Open Questions`

5. **判断可交付性**
   - 若规则、契约、状态变化、非目标和阻塞点都已清晰：标记 `Ready for test/design`
   - 若仍缺少会改变测试设计或实现边界的信息：标记 `Blocked`

6. **审查 `TechnicalSpec`**
   - 审查指令正文使用 `prompts/spec-review.md`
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
     - 指向本 spec → 自行修复后重新收敛
     - 指向建模缺口 → 停止推进，`blocked-upstream` + `Upstream Blocker: modeling + <reason>`
     - 指向 Epic 模块边界 / 契约 → `Upstream Blocker: plan + <reason>`
     - 指向需求语义冲突 → `Upstream Blocker: clarification + <reason>`
   - 在编排语境下，把实际档位、降级原因与审查记录路径写入 `StageResult`（字段定义见
     `../spec-driven-dev/templates/stage-result.md`）

7. **交棒下游**
   - 产出 `TechnicalSpec`，供下游阶段消费

## 产物与格式

### 主要产物

- **TechnicalSpec**：使用 `assets/templates/technical-spec.md`

### 模板

模板单一真源：`assets/templates/technical-spec.md`

关键字段：

- `Goal`
- `Source Inputs`
- `Upstream Models`（有模型时必填；没有模型时写 `N/A`）
- `Scope`
- `Non-Goals`
- `Acceptance Signals`
- `Rules`
- `Interfaces`
- `States`（可选）
- `State Transitions`（可选）
- `Non-Functional Constraints`（可选）
- `Assumptions`
- `Blocking Questions`
- `Open Questions`
- `Status: Ready for test/design | Blocked`

Golden examples：见 `references/golden-examples.md`

### 验收标准

- 下游看到产物后，能直接开始设计测试场景
- 下游看到产物后，能知道本模块明确不做什么
- 下游看到产物后，能知道什么结果算该 spec 成立
- 若上游提供了模型，下游看到产物后，能知道本 spec 依赖了哪些模型输入
- 若涉及状态变化，状态与转换规则不靠猜测
- `Blocked` 状态必须把真正阻塞测试/实现的问题写进 `Blocking Questions`

## 质量门槛

> 遵循全局上下文中的“代码质量基础规范”

### 本 skill 特定检查

 - [ ] `Goal / Source Inputs / Scope / Non-Goals / Acceptance Signals / Rules / Interfaces` 七项齐全
 - [ ] 有上游模型时，`Upstream Models` 已填写；没有模型时明确写 `N/A`
 - [ ] 所有业务规则都来自 requirement baseline、模型或 plan，而不是凭空补设，且在 spec 中可追溯
- [ ] 若模型里存在不变量、派生关系或状态机，spec 中有对应落位
 - [ ] `Assumptions`、`Blocking Questions` 与非阻塞 `Open Questions` 明确区分
- [ ] 产物不包含测试代码、实现代码或具体文件级实现步骤
- [ ] 若状态为 `Ready for test/design`，下游无需再靠猜测补全主路径语义
- [ ] 已按 handoff 或独立调用显式指定的档位执行；两者均未指定时默认 `self`；步骤 6 findings
      已逐条裁决，发生降档时已写明原因
- [ ] 审查发现指向上游（建模 / plan / 需求语义）时已停在 `blocked-upstream` + `Upstream Blocker`，未自行回退到上游 skill

## 验证方式

> 遵循全局上下文中的“验证方式通用流程”

### 本 skill 特定验证

1. 让阅读者回答：这个模块到底要做什么、不做什么？
2. 让阅读者回答：有哪些必须满足的规则和接口约束？
3. 让阅读者回答：什么结果算该 spec 成立？
4. 若涉及状态变化，让阅读者回答：哪些转换合法、哪些非法？
5. 让阅读者回答：哪些问题阻塞下游，哪些只是遗留问题？
6. 让阅读者回答：步骤 6 审查用了哪个档位、发现了什么、每条怎么裁决的？答不出说明审查被跳过或无记录
7. 若 1-6 中任一回答为否，说明 `TechnicalSpec` 仍不够清晰

## 反模式合集

> 本节用 ✗/✓ 对照列出**使用本 skill 时**容易出错的方式。LLM 对反例敏感度高于正例——单纯说"应该 X"不如说"不要 Y，因为 Z"。

✗ **Spec 中写实现代码 / 文件级步骤**
为什么错：Spec 是"做什么 + 契约"，不是"怎么写代码"。混进实现 lock 死下游灵活性，实现不一定按这个写法。
✓ 只写规则 / 接口 / 状态 / 非目标，把 how 留给 implementation 阶段。

✗ **Non-Goals 缺失或一笔带过**
为什么错：Non-Goals 是模块边界的安全带；缺了，下游测试设计和实现都会越界到隔壁模块的职责。
✓ 明确写本模块不负责什么，特别是 plan 同期其他模块的职责。

✗ **业务规则凭空补设，没有 source 追溯**
为什么错：Spec 应该是 requirement / model / plan 的翻译，不是再创作。补设规则导致下游修了 spec 找不到对应原始约束，决策无 trail。
✓ 每条 Rule 能追溯到 requirement baseline / model / plan 的具体来源；找不到来源时升级到 Blocking Questions。

✗ **状态机隐含在文字描述里，没显式列 States / Transitions**
为什么错：测试无法机械覆盖每个 transition，实现容易漏 case（特别是非法转换）。
✓ 涉及状态变化必须显式列 `States` + `State Transitions`，每条 transition 标合法/非法。

✗ **`Status: Blocked` 只写"信息不足"**
为什么错：阻塞理由不具体 = 用户不知道补什么才能 unblock，循环往复。
✓ Blocking Questions 写具体哪个边界 / 规则 / 契约缺失，给出 unblock 所需的最小输入。

## 不覆盖范围

- 不负责需求澄清
- 不负责领域建模、状态机建模、流程建模本身
- 不负责测试实现或功能实现
- 不负责 Epic plan 编排或模块拆解

## 覆盖声明

**v0.2.1**：worker 独立调用且未明确指定 `subagent` / `cross-agent` 时，步骤 6 默认使用
`self`；默认自审仍执行完整审查 prompt、findings 裁决与修复。

**v0.2.0**：新增步骤 6「审查 `TechnicalSpec`」，审查 prompt 由 `spec-driven-dev` 迁入本 skill 的 `prompts/spec-review.md`；执行器档位取 `StageHandoff.Review Executor`，编排语境下把档位与审查记录写入 `StageResult`。

## 引用资料

- `assets/templates/technical-spec.md` — 标准产物模板
- `references/spec-checklist.md` — 编写与审查清单
- `references/golden-examples.md` — `Ready` / `Blocked` 示例产物
- `prompts/spec-review.md` — 步骤 6 的审查指令正文（三档共用）
- `../spec-driven-dev/guides/review.md` — Review Executor 三档语义、派生与降档规则的唯一真源
- `../spec-driven-dev/templates/stage-result.md` — 编排语境下审查字段与 `blocked-upstream` 的登记格式
