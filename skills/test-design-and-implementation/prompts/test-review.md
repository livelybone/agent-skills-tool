# 提示模板 — 审查测试代码

本文件是审查指令正文模板，`cross-agent` / `subagent` / `self` 三档共用，不是可直接传给 `run_agent.sh` 的协议 prompt 文件。档位语义与派生规则见 `../../spec-driven-dev/guides/review.md`。`cross-agent` 档由 `multi-agent-loop` 合成 `agent-task.md` 后执行；`subagent` / `self` 档直接按本文正文执行单轮审查。三档共用同一份审查项，降档只降低独立性。

使用独立 agent 审查当前测试代码，目标是检查 `Test Scenarios -> Executable Tests` 的翻译是否完整、准确，并找出追溯断链与过度测试问题。

## 输入

- 已批准的 `Test Scenarios`
- 当前实现的测试文件
- 源 `TechnicalSpec`（仅供「可执行级抽验」逐条核对 `Acceptance Signals` 与 `Rules` 使用；**不得据此扩展场景范围**，范围仍以已批准的 `Test Scenarios` 为准）
- 若源 `TechnicalSpec` 的 `Upstream Models` 非 `N/A`：对应建模文件
- 若场景的 `upstream-ref` 统一走 `N/A + <reason>`：按 `../../spec-driven-dev/guides/upstream-ref.md` 中定义的 N/A 规则审查

## 审查重点

### 1. 追溯链完整性

- 每个测试是否都带合法的 `@scenario`、`@spec-ref`、`@upstream` 三元组
- `@scenario` 是否指向真实存在的 `Scenario ID`
- `@spec-ref` 是否指向 `TechnicalSpec` 中真实存在的章节，并与对应场景声明的 `spec-ref` 一致
- `@upstream` 是否与对应场景的 `upstream-ref` 一致
- 若存在建模文件：`@upstream` 指向的锚点是否真实存在
- 若场景 `upstream-ref` 为 `N/A + <reason>`：`@upstream` 是否一致写成 `N/A + <reason>`，而不是伪造建模锚点

追溯断链、伪造上游引用、或 `N/A` 路径下越界写入建模锚点，都应按本任务严重度中的最高级别处理。

### 2. Scenario -> Test Coverage

- 每个场景是否至少有一个对应测试
- **可执行级抽验**：对 `TechnicalSpec` 的每一条 `Acceptance Signal` 与每一条 `Rule`，沿
  「Signal/Rule → 场景 → 测试」链走到底，确认终点是一个**真实断言**而不是断在某个没有
  测试的场景上。链断在哪一环就指出哪一环（缺场景 → 回场景修订；缺测试 → 本阶段补）
  - 「覆盖」= 能追溯到**某个已存在的断言**，不要求专属测试。一个 `[INTEGRATION]` 测试
    同时覆盖多条 Signal / Rule 是正常且更优的结果
  - 本项是**追溯性检查**，不是补测清单。不得据此要求「每条 Signal / Rule 各建一个测试」；
    若发现 1:1 拆分产生了大量琐碎 `[UNIT]` 测试，那是 overtest，按 §4 处理
- 若存在 `Upstream Models` 且含 `Invariant.*.cross.*`：该跨模块不变量是否由**执行者模块**
  （能在本模块内完成校验的一方）的测试负责验证？验证责任落在被引用方而非执行者 →
  标 `[Major][跨模块不变量归属错误]`
- `[CRITICAL]` 场景是否被优先且完整地覆盖
- 测试是否覆盖了场景中明确写出的行为、错误语义、权限边界、状态变化和非功能断言
- 是否存在只覆盖了一半预期行为的测试
- 只验证导出存在、模块可 import、或文件存在的测试不算覆盖

对高风险场景的缺测或关键断言缺失，应按本任务严重度中的高等级处理。

### 3. Scope Violations

- 哪些测试在测场景之外的新行为
- 哪些测试把场景改写成了不同的边界或语义
- 哪些测试已经偏到实现路径，而不是场景描述的外部行为

### 4. Overtest Findings

- 哪些测试耦合私有 helper、内部调用顺序、内部状态存放位置或脆弱快照
- 哪些测试只是琐碎断言、重复路径或低价值冗余
- 对每个 overtest finding 说明：为什么它不在保护场景行为；删除后是否仍保留真实业务风险覆盖

### 5. Test Integrity

- 是否存在 `skip` / `todo` / `xit` / `xtest` 一类被跳过的占位测试
- 是否存在 `expect(true).toBe(true)`、只断言“不抛错”、或其他无法形成真实行为约束的弱断言
- 若使用 stub：stub 是否只保证公开契约与 import 可解析，而没有偷带业务逻辑、硬编码返回值、条件分支或真实副作用

### 6. Coverage Matrix View

- 审查时按 `Scenario ID -> tests` 的方式逐项核对
- 对每个场景给出：对应测试、断言摘要、缺口或越界问题
- 不需要重写测试，只输出 findings

## 严重度

级别类型固定为 `Critical / Major / Minor / Info` 四档（`multi-agent-loop` 协议不变量）。本任务下的具体含义如下——controller 合成 `agent-task.md` 时把这四行原样写入 `<严重度定义块>` 槽位：

- `[Critical]`：追溯断链、伪造上游引用、`[CRITICAL]` 场景未被测试覆盖，或测试断言错误翻译了场景语义
- `[Major]`：非 `[CRITICAL]` 场景的关键断言缺失、scope violation、overtest 导致实现细节耦合、`skip`/`xit` 占位或弱断言占位
- `[Minor]`：断言表述优化、测试命名偏差、非关键的重复或冗余
- `[Info]`：观察，无需动作

## 审查原则

- 只对照已批准的 `Test Scenarios` 审查，不自行从 `TechnicalSpec` 扩展新范围。唯一例外是 §2 的「可执行级抽验」：那里读 `TechnicalSpec` 只为**沿已有追溯链核对终点是否为真实断言**，不是为发现新的应测项——发现某条 Signal / Rule 在场景层就没有覆盖时，指出"链断在场景层"并回场景修订，不在本 prompt 里直接提新场景
- 只看测试断言是否正确翻译场景，不审查功能实现代码
- `[CRITICAL]` 场景优先
- 覆盖不足与过度测试同等重要
- 若问题会改变场景边界，指出应回到场景修订，而不是直接要求补写测试
