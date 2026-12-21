# 上游覆盖 — 建模追溯与覆盖

本 guide 只补充 `SKILL.md` 中 Workflow Verification 阶段的 upstream coverage 校验规则，不定义 workflow 顺序或 worker 内容语义。

## 为什么需要建模追溯

spec-driven-dev 的 plan，以及下游 worker 产物（tech spec / test / impl）必须**可追溯到建模文件**（`modeling-first` v0.3+ 产出的 `docs/models/<scenario>/<name>.md`）。

不做追溯的后果：LLM 会在 Spec/Test/Impl 阶段悄悄忽略建模声明的不变量、引入建模未声明的字段、或把派生值当独立输入——回到 `modeling-first` 要解决的模式匹配问题。

本文档定义上游覆盖矩阵（Upstream Coverage Matrix）的结构、生命周期和机械校验规则，**包括矩阵状态 `⚠️ NOT APPLICABLE`（上游锚点无下游实现）的规则**。

`upstream-ref` 的语法、锚点命名、各阶段落位方式，以及 `upstream-ref: N/A`（下游产物无上游锚点）的规则见 `upstream-ref.md`。两个 N/A 同名不同义、方向相反，理由清单不通用。

## 上游覆盖矩阵

### 生命周期：按建模单元持久累积

矩阵是**仓库长期产物**，不是每次增量重建的临时文件。每个建模单元对应一个矩阵文件：

```
docs/models/<scenario>/<name>.md   →   docs/coverage/<scenario>/<name>.md
```

- **首次**为某个单元建立矩阵时，必须枚举该单元的全部锚点——这一次全量成本不可免，它是"没有锚点被悄悄漏掉"的证明。
- **后续增量**只新增或更新自己涉及的行；历史增量留下的 `✅` 行连同其位置一起结转，不需要重写，也不需要为范围外的锚点补 `⚠️ NOT APPLICABLE`。

**为什么要持久化**：门禁的枚举单位是建模文件，工作单位是增量。若矩阵每次重建，一个 60 锚点的单元在只动 2 个锚点的增量里也要重新处理 58 行——成本 O(文件锚点数) 而非 O(改动锚点数)，且每次增量重复支付。这种压力下唯一理性的应对是批量填 `NOT APPLICABLE`，而 `NOT APPLICABLE` 只做形状校验（见「校验 2」），结果是门禁全绿而真实覆盖未知。持久化把全量枚举成本变成一次性的。

`DeliveredChange` 里的 `Upstream Coverage Matrix` 章节保留，但语义改为**本次增量视图**：只列本轮新增或变更的行，供审查者聚焦。机械校验跑的是持久矩阵文件，不是交付报告里的章节。

### 结构

```
| upstream 条目 | Scenario ID | spec-ref | Test 位置 | Impl 位置 | 状态 |
|--------------|-------------|----------|----------|----------|------|
| <doc>#<anchor> | <Scenario ID 或 N/A> | <spec 章节名> | <file:Scenario ID> | <file:symbol> | ✅ / ⚠️ NOT APPLICABLE + 理由 |
```

`DeliveredChange` 里的增量视图在上表前**多一列 `Coverage File`**，其余列与语义完全一致：持久矩阵一个文件只对应一个建模单元，行不需要自报归属；增量视图会横跨多个单元，必须逐行标明写回哪个矩阵文件。除这一列外两者可直接搬运。

**位置格式必须抗行号漂移**：矩阵持久化后，`file:line` 会被无关编辑冲烂——脚本只校验 `1 <= 行号 <= 文件行数`，指错行仍然静默通过。因此：

- `Test 位置` 写 `<file>:<Scenario ID>`（如 `tests/order.test.ts:S-1`）。测试文件里已有 `// @scenario S-1` 追溯注释（约定见 `test-design-and-implementation`），ID 不随行号漂移
- `Impl 位置` 写 `<file>:<symbol>`（如 `src/order.ts:generateCsv`）
- 只有在确实无符号可指时才退回 `file:line`，并知悉该行号在后续增量中会腐烂

### 必须覆盖的建模条目类型

| 来源 | 应覆盖的内容 |
|-------------|------------|
| `domain/<name>.md` Aggregates | 每个聚合锚点至少在 Plan 中被某个模块"持有"（Plan 阶段校验）|
| `domain/<name>.md` Entities | 每个实体（`Entity.*` 锚点）至少有一个场景/测试验证其核心行为；属性级覆盖通过 Invariant / Derivation 锚点间接保证，不要求属性级独立锚点 |
| `domain/<name>.md` Relationships | 每条关系（`Rel.*` 锚点）至少有一个场景/测试验证其基数、所有权或删除语义；跨模块关系必须在 Plan 的"模块依赖"或"产出契约"中体现（`process/<name>.md` 的 `Rel.*` 同等处理）|
| `domain/<name>.md` Derivation Chains | 每条派生链必须有测试：输入根变量，断言派生值等于等式结果 |
| `domain/<name>.md` Invariants | 每条不变量至少一条断言测试或 property-based 测试；跨模块不变量（`Invariant.*.cross.*`）在执行者模块测 |
| `ui/<name>.md` / `components/<family>.md` | Entity（视图模型）、Component、Derivation、Invariant、StateMachine 各自对应 UI 场景/组件测试；Component 的视觉派生映射到视觉回归 |
| `process/<name>.md` | Process 主体对应端到端场景；Rel 对应跨模块契约验证；Invariant 对应流程内约束测试 |
| `state-machine/<name>.md` | StateMachine 覆盖状态转换路径；Invariant 覆盖状态机约束 |

### NOT APPLICABLE 的判断

> 注意方向：这里的 `⚠️ NOT APPLICABLE` 说的是**上游锚点没有对应的下游实现**。反方向（下游产物不对应任何上游锚点）标的是 `upstream-ref: N/A`，规则见 `upstream-ref.md`。两者同名不同义，不要混用。

矩阵持久化后，"本轮不涉及"**不再是** `NOT APPLICABLE` 的使用场景——该锚点要么已由历史增量覆盖（`✅` 行直接结转），要么从未被覆盖过（那它就是真缺口，必须处理）。`NOT APPLICABLE` 只留给"这个锚点在可预见范围内都不会有下游实现"。

允许标注 `⚠️ NOT APPLICABLE + 理由` 的情形：

- 建模条目是**元信息**（如单元头部的 Context / Source / Date），不是行为/约束
- 建模条目是**非功能性约束**（如性能、合规），由其他 skill（如 `test-quality-gate`）覆盖
- 建模条目描述的是**未来扩展**（标注为 `future` / `out-of-scope`）

**不允许**的情形：

- "这条不变量太难测" — 必须测，不变量是硬约束
- "这个派生关系很显然" — 显然也要测，避免偷偷改成独立字段
- "实体 X 本轮用不上" — 持久矩阵下这不成立：不涉及就不该动这一行，而不是标 `NOT APPLICABLE`

## 机械校验

参考实现脚本：`$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh`

```bash
bash "$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh" \
  --upstream docs/models/domain/order.md \
  --matrix docs/coverage/domain/order.md \
  --refs-glob 'tests/**/*.test.ts,docs/scenarios/**/*.md'

# 回归测试（在修改脚本后 / CI 里常跑）：
bash "$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh" --self-test
```

多个建模文件用逗号分隔：`--upstream docs/models/domain/order.md,docs/models/ui/order.md`

**路径约束**（与 `modeling-first` 的硬耦合）：`--upstream` 指向的文件路径必须以 `<scenario>/<name>.md` 结尾，其中 `<scenario>` 是固定 5 个 scenario 之一（`domain` / `ui` / `components` / `process` / `state-machine`），`<name>` 是 kebab-case。其他路径一律被脚本拒绝（exit 1）。

**身份解析**：refs 通过最后两段路径（`<scenario>/<name>.md`）与注册的 upstream 匹配——支持 `docs/models/domain/order.md#...` 与 `domain/order.md#...` 两种写法都能解析到同一 upstream。单次运行中不允许两个 `--upstream` 共享同一身份（即 `<scenario>/<name>`），否则 exit 1。

### 单元级联动约定（持久矩阵的配套责任）

持久化带来一个新缺口：结转的 `✅` 行不再被任何人重读。若有人改了 `Invariant.Order.1` 的定义而实现没跟上，脚本查不出来——它只校验锚点存在、位置存在，不校验语义（见「脚本边界」）。

配套约束是 worker 责任，**不是机械门禁**：

> 同一次改动若触及 `docs/models/<scenario>/<name>.md`，必须同时更新 `docs/coverage/<scenario>/<name>.md`，并复查其中结转的 `✅` 行。

复查结果写进 `DeliveredChange` 的 `Carried-Forward Rows Rechecked` 节，由 `feature-implementation-from-spec/prompts/impl-review.md` 的「结转行复查」检查项审查，缺失标 `[Critical][结转行未复查]`。

**为什么这层只能是人工的**（必读）：

- 文件级的"模型改了矩阵也必须改"可以写成 CI 判 diff 的检查，但它只能证明**有人打开过那个文件**——加个空格就能通过。这与 `NOT APPLICABLE` 只做形状校验是同一类弱点，用它去补另一个洞收益可疑，因此本 skill 不提供对应脚本，也不要求消费方配置。
- 曾考虑过在脚本里做锚点内容摘要（digest）来精确定位改动锚点，已放弃——锚点块边界（"到下一个锚点或 EOF"）在文件末尾会吞入无关章节，且在两锚点间插入新锚点会改变前一块的内容，对未改语义的锚点误报；误报多的门禁会被无视，退化成它本要解决的问题。

机械层能覆盖到的部分止于 `Impl 位置` 用符号名时的删除/改名探测（见「脚本边界」）。其余交审查链，这是明知的取舍，不要在文档里把它说成门禁。

### Epic 多模块场景的调用方式

Epic 涉及多个建模单元（scenario × name 组合），需**按身份分别运行**。身份在同次运行内必须唯一（如 `domain/order.md` + `domain/payment.md` 可共存；`order/domain/order.md` + `other/domain/order.md` 不可共存——后两者身份都是 `domain/order.md`）。

必需执行顺序：

1. 运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-plan-structure.sh --plan <plan.md> --upstream <Epic 涉及的所有聚合来源单元>`。
2. 针对 Plan 实际引用的单元运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh`，校验 Plan 引用。
3. 按建模单元分别运行 `$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-upstream-coverage.sh`，校验 Spec/Test/Impl 覆盖。

自动化封装应留在具体项目中；本 guide 只定义必需调用，不维护某个仓库专属的 shell loop。

脚本执行以下检查：

### 校验 1：upstream-ref 存在性

扫描所有产物（矩阵 + `--refs-glob` 匹配到的文件）中的 `upstream-ref: <doc>#<anchor>` 和 `@upstream <doc>#<anchor>`，对每条：

1. `<doc>` 的最后两段路径必须匹配 `<scenario>/<name>.md`，且 scenario 是 5 个固定 scenario 之一，且能通过身份匹配到某个 `--upstream` 列表中的已注册文件（**按身份匹配**——完整路径前缀仅作人类可读提示，脚本不校验其正确性；这让模块重构/移动不破坏历史 refs，但也意味着过期路径前缀不会被自动发现）。**单次运行中不允许两个 `--upstream` 文件共享同一身份**，否则脚本在加载阶段直接 exit 1；多单元场景需按身份分别注册
2. `<anchor>` 必须匹配形状正则 `[A-Z][A-Za-z0-9]*\.[A-Za-z0-9._-]+`（大驼峰前缀 + `.` + 名字），且以 `<!-- anchor: <Name> -->` HTML 注释形式在该建模文件中声明（不接受 markdown heading / 纯加粗文本作为锚点）。**命名空间合法性**（前缀是否属于当前约定类别、是否适配对应 scenario）由 `../../modeling-first/prompts/modeling-review.md` 的建模审查兜底——脚本只做形状 + 存在性校验，`modeling-first` 扩展命名空间时无需改脚本

3. 若引用写的是 `N/A`，必须带理由：`upstream-ref: N/A + <具体理由>`。裸 `N/A` 或 `N/A +` 后无内容一律拒绝（规则的权威定义在 `upstream-ref.md`，此处只说明机械校验点）

由于锚点正则不包含括号/标点，嵌在中英文括号/逗号/句号中的引用会在正则层面自然截断，脚本不做额外剥离。任一失败 → CI 失败（exit 2），输出违规清单。

### 校验 2：上游覆盖率

扫描上游文档的所有锚点，对每个锚点：

1. 在 Upstream Coverage Matrix 中必须能找到对应行
2. 对应行状态必须是 `✅` 或 `⚠️ NOT APPLICABLE + <非空理由>`
   - **状态只从该行的最后一个非空单元格读取**，不是整行匹配。别的列里出现 `✅`（备注、嵌套示例）不能让一个真实状态为 `❌` 的行判为已覆盖
   - 因此 `状态` 必须是矩阵的最后一列；不要在它后面加备注列
   - **只接受 `+` 作为理由分隔符**；冒号 `:` 不被接受（避免与 `doc:anchor` 引用产生歧义）
   - 理由必须非空（至少一个非空白字符）

任一缺失或状态无效 → CI 失败（exit 3）。

### 校验 3：矩阵引用真实性

矩阵的每个 Spec/Test/Impl 位置都必须真实存在。允许两种格式：

1. **`file.ext:<lineno>`** — 整数行号，必须满足 `1 <= lineno <= 文件行数`
2. **`file.ext:<token>`** — 单一 token（正则 `^[A-Za-z_][A-Za-z0-9_-]*$`），按全词匹配在文件中出现。token 既可以是代码符号（`generateCsv`），也可以是 Scenario ID（`S-1`）——后者是 `Test 位置` 的推荐形式。匹配按**整 token** 判定（前后字符都必须在 `[A-Za-z0-9_-]` 之外），因此 `S-1` 既不会匹配 `S-10`，也不会匹配 `S-1-extra`。注意这里不能用正则 `\b`：`\b` 把 `-` 当边界，会让 `S-1` 命中 `S-1-extra`

**复杂符号**（含空格、括号、点号等，如 `get total()`、`Class.method`）**必须**用行号形式，不得写为 token——否则被视为 INVALID SUFFIX（防止因截断导致的误匹配）。

行号形式的已知弱点：脚本只校验行号在文件范围内，**指错行不会被发现**。持久矩阵下无关编辑会让行号漂移，因此 `Test 位置` / `Impl 位置` 应优先用 token 形式（见「结构」）。

虚假引用 / 无效行号 / 无效后缀 → CI 失败（exit 4）。

### 脚本边界（必读）

`check-upstream-coverage.sh` 是**位置存在性**校验，不是**语义对齐**校验：

- ✅ 脚本校验：锚点是否在上游建模文件中以 `<!-- anchor: ... -->` 注释声明；`upstream-ref` 引用的 `doc#anchor` 是否存在；矩阵每个锚点是否有行；矩阵每个 `file:line` / `file:<token>` 是否真实存在于文件
- ❌ 脚本**不**校验：矩阵里指向的位置处的代码/测试是否真正承载了对应锚点的领域语义（如 `Invariant.Order.3` 指向 `src/order.ts:42` 时，脚本不会验证第 42 行真的实现了该不变量）
- ❌ 脚本**不**校验：锚点内容自上次覆盖以来有没有变过。持久矩阵中结转的 `✅` 行不会被脚本重新审视——这一层**没有机械兜底**，完全由「单元级联动约定」的 worker 责任 + `impl-review.md` 的结转行复查检查项承担
- ❌ 脚本**不**校验：跨锚点、跨建模单元的语义漂移（锚点 A 文本未变，但它依赖的锚点 B 变了）。任何机械手段都覆盖不到这一层

一个例外值得点明：`Impl 位置` 用符号名时，实现被**删除或改名**会让 Check 3 报 `SYMBOL NOT FOUND`（exit 4）。这是持久矩阵白赚的腐烂探测——覆盖不到的是"符号还在、语义被掏空"，那仍属上面第一条。

语义对齐的兜底在多层：

1. **独立审查**（各 worker 的 Spec/Scenario/Test review prompts 的"上游对齐检查"节，档位见 `review.md`）——人/agent 读代码和锚点比对
2. **测试本身**——测试名、断言对应锚点语义，Red Run 按场景核对行为缺口。待实现的行为应有对应的有效失败，已有行为的对照应通过
3. **实现阶段的矩阵审查**——`feature-implementation-from-spec/prompts/impl-review.md` 的「Upstream Coverage Matrix 校验」节必须至少抽样校对几条高风险条目的语义对齐（编排层不再有独立的 Coverage Matrix Review 阶段）
4. **建模单元被改动时的结转行复查**——本次改动触及某个建模单元时，该单元矩阵里**结转的历史 `✅` 行**必须被重新对照一遍，而不只看本轮新增的行。这是持久化换来的成本：全量枚举只付一次，代价是结转行的复查责任落在这一步

因此：位置存在性的 fail-closed 保证上游条目不被"悄悄漏掉"，语义对齐由审查链承担。agent 不得以"脚本通过了"为由跳过语义对齐审查。

### 校验 0：矩阵预处理（fail-closed）

在三项正式校验前，脚本会先对矩阵做一次 HTML 注释剥离。以下结构被视为 malformed，直接失败（exit 5）：

- 嵌套注释：`<!-- outer <!-- inner --> outer -->`
- 未闭合注释：文件末尾仍处于 `<!--` 打开状态
- 散落的闭合：`-->` 没有对应的 `<!--`

目的是防止 matrix 被故意或无意地用畸形注释隐藏/伪造 ref。

## 与 Workflow Summary 的关系

Auto 模式下，每次 upstream 回修（见 `workflows/epic.md`）必须记入编排层的变更记录；对应建模单元的持久矩阵文件也必须随之更新。

workflow summary 应包含：

- 本次增量在各持久矩阵文件中新增/变更的行（不是矩阵全文——全文在 `docs/coverage/` 里）
- upstream 回修次数和每次的原因
- 本次新增的 NOT APPLICABLE 条目清单及理由
