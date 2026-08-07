# 提示模板 — 审查测试场景

本文件是审查指令正文模板，`cross-agent` / `subagent` / `self` 三档共用，不是可直接传给 `run_agent.sh` 的协议 prompt 文件。档位语义与派生规则见 `../../spec-driven-dev/guides/review.md`。`cross-agent` 档由 `multi-agent-loop` 合成 `agent-task.md` 后执行；`subagent` / `self` 档直接按本文正文执行单轮审查。三档共用同一份审查项，降档只降低独立性。

使用独立 agent 审查当前 `Test Scenarios`，目标是找出覆盖缺口、错误标记、越界场景和过度测试问题。

## 输入

- `TechnicalSpec`
- 当前 `Test Scenarios`
- 若 `TechnicalSpec` 的 `Upstream Models` 非 `N/A`：对应建模文件

### 0. Spec 覆盖完整性（硬性，优先做，逐条核对不要抽样）

这一节要求**按 `TechnicalSpec` 的条目逐条打勾**，而不是笼统判断"覆盖得够不够"。对每一项
给出「已覆盖 → 场景 ID」或「未覆盖」：

- `Acceptance Signals` 的**每一条**是否至少有一个场景覆盖？未覆盖标 `[Critical][Acceptance Signal 未覆盖]`
- `Rules` 的**每一条**是否至少有一个场景断言？关键规则是否标了 `[CRITICAL]`？未覆盖标 `[Major][Rule 未覆盖]`
- `Interfaces` 中声明的**每个契约**、每个错误语义、每个权限边界是否都有 `[CONTRACT]` 场景？未覆盖标 `[Major][契约未覆盖]`
- `State Transitions` 中的每个合法转换 + 关键非法转换是否都有对应场景？未覆盖标 `[Major][状态转换未覆盖]`
- `Non-Functional Constraints` 中可测试的条目是否都有对应场景？未覆盖标 `[Major][非功能约束未覆盖]`

若 `Upstream Models` 非 `N/A`，同样逐条核对：

- 每条 `Invariant.*` 是否有 `[PROPERTY]` 或行为场景守护？未覆盖标 `[Critical][Invariant 无场景保护]`
- 每条 `Derivation.*` 是否有场景验证（至少一个典型输入 + 一个边界）？未覆盖标 `[Major][Derivation 未验证]`
- 每条 `Rel.*` 跨模块关系是否有 `[CONTRACT]` 或 `[INTEGRATION]` 场景覆盖其事件/引用/命令/快照契约？未覆盖标 `[Major][跨模块契约未覆盖]`
- 每条 `Invariant.*.cross.*` 是否由**执行者模块**（能在本模块内完成校验的一方）的场景负责验证？归属落在被引用方而非执行者 → 标 `[Major][跨模块不变量归属错误]`

### 1. Coverage Gaps（§0 未覆盖的部分）

§0 已按 `TechnicalSpec` 条目逐条核对，本节**不重复**那些检查项，只看 spec 条目之外的缺口：

- 是否遗漏主流程（`Acceptance Signals` 之外的隐含成功路径）
- 是否遗漏失败路径（spec 未显式写出但由 `Rules` / `States` 可系统推导出的）

**危险边界按类别逐项检查**，不接受"边界已考虑"这种整体结论。

**先确定作用域**（与 `SKILL.md` 步骤 2 一致）：每条会产生副作用的 `Rule`、每个有输入约束
的 `Interface`。副作用指改变持久化状态、发出外部调用或事件、更新缓存、产生资金/权限效果；
纯计算、纯读取、纯格式化不在作用域内。**作用域外的项不要求任何危险边界场景**。

对作用域内的每一项过这 5 类：

- 空值 / 缺失值
- 边界值（min / max / off-by-one）
- 非法状态（状态机中未声明的 state + event 组合）
- 权限边界（未授权、跨租户、降权）
- 并发 / 重入（含幂等：接口可能被重试时，重复执行是否等价于执行一次）

不适用的类别应写明"不适用 + 理由"，**写了理由即视为合规，不产出场景是正确结果**。只有
「既无场景又无不适用理由」才标 `[Major][危险边界遗漏]`，并列出具体是哪几类。不得因为
某一类没有场景就直接判缺口。

### 2. Scenario Marking

- `[CRITICAL]` 标记是否合理
- `CONTRACT / INTEGRATION / PROPERTY / UNIT` 类型是否合理
- 每个场景的 `upstream-ref` 是否真实、必要，且符合全局 `upstream-ref` 规范
- expansion pass 新补场景是否真的有明确业务风险支撑

### 3. Scope Violations

- 场景是否引入了 `TechnicalSpec` 未声明的新行为
- 若存在 `Upstream Models`：场景是否越过模型边界，测试未建模的行为

### 4. Overtest Findings

- 哪些场景在测私有 helper、实现细节、琐碎逻辑、脆弱快照或重复路径
- 对每个问题说明：为什么属于 overtest；删除后是否仍保留真实业务风险覆盖

## 严重度

级别类型固定为 `Critical / Major / Minor / Info` 四档（`multi-agent-loop` 协议不变量）。本任务下的具体含义如下——controller 合成 `agent-task.md` 时把这四行原样写入 `<严重度定义块>` 槽位：

- `[Critical]`：场景缺口或越界会直接导致错误功能约束、安全/权限风险、资金风险、数据完整性风险，或让后续测试建立在错误边界上
- `[Major]`：重要主流程、失败路径、契约风险、关键状态转换遗漏；会实质影响测试覆盖边界，必须修正
- `[Minor]`：非关键覆盖优化、标记优化、轻微重复；不改变核心测试边界
- `[Info]`：观察，无需动作

## 审查原则

- 聚焦场景质量，不审查测试代码实现
- 优先指出会改变测试边界或交付风险的缺口
- 不重写整份场景列表，只给出 findings
- 对新增补充场景，必须说明不测试会造成什么具体业务风险
