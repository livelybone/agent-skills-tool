# 第 10 步的评审、验收与返工

第 10 步由主控收口。先完成已有的机械校验，再分别回答 **实现是否正确** 和 **用户目标是否实现**。
它不改变步骤 3–9 各自的审查职责、用户授权、风险等级或人工确认点。

## 在开发前固定判据

从用户原始目标和已确认的 Acceptance Signals 提取必验场景，写清前置条件、动作、预期、
环境与证据要求。把每条稳定编号记入主检查点的 `Acceptance Signals`，正文沿用需求来源。
不要让开发或验收方按完成情况删减编号。改变目标需要显式确认和新的基线。

同一需求只用一个主检查点。Single 用 `single/checkpoint.md`，Epic 用 `_workflow/checkpoint.md`，
都相对 `.spec-driven-dev/<run>/`。Epic 收集各模块与跨模块验收编号，模块会话只上报证据和回退请求，
由主控串行裁决。只有新基线第一次启动时 `Rework History` 才可初始化为 `[]`。

## 在最终版本取证

1. **机械校验**。按模式运行原有 plan、持久矩阵和审查记录检查。核对真实产物、判据覆盖和档位。
   Shell 脚本只检查各自的结构条件，失败按原归属处理，不得用本页脚本替代。
2. **代码评审**。使用同级 [code-review](../../code-review/SKILL.md) 核对实际交付差异，
   包括跨模块边界、缺失的约束测试与上轮反例。步骤 9 已覆盖同一版本、完整范围、同一审查标准且
   档位足够时引用原证据，只补缺口。补审沿用 `guides/review.md` 中实现审查的档位与权限，
   缺少必需执行器时阻塞。无需增加一个内容 stage。
3. **业务验收**。按同级 [validation](../../validation/SKILL.md) 从原始目标出发，对每个编号
   观察实际行为。分开写明自验或独立复验。采用已有证据必须核实其目标和覆盖，CI 通过、
   `DeliveredChange.Validation` 里的构建结果、评审通过均不能直接填作业务 PASS。
   独立执行者只接收任务范围内的验收判据、对象和必要操作材料。无授权不派生。
4. **绑定目标**。独立取得当前目标标识，至少包含交付内容签名与验收环境。工作树签名按
   [复用规则](reuse.md) 覆盖分支、暂存、未暂存和未跟踪内容。已部署版本要核对构建与源版本的映射。
   组合交付使用可追溯的版本清单摘要。只在确认映射后给证据填同一标识，禁止用报告里的旧值
   反填当前目标。版本或要求变化，受影响证据作废。

## 记录与运行

主控把每次结论存到主检查点旁的 `verification/<决策序号>.json`。在 `Artifact Index` 用
`single/verification` 或 `_workflow/epic-summary` 指向最新报告，在 Decision Log 记录历史路径。
不覆盖前一轮。每项 `evidence` 指向独立观察索引中的稳定编号。
原始材料不明、不可读或版本对应关系未核实时填 UNKNOWN，记录缺口。不能只写“通过”。

下面示例的主检查点已有这些字段，字段值不带反引号。正式工作沿用完整检查点。

```text
**Run Mode**: auto
**Scope**: single-module
**Requirement Baseline ID**: req-7@r1
**Acceptance Signals**: ["open","closed"]
**Rework History**: []
```

```json
{
  "baseline": "req-7@r1",
  "review": {"target": "R7@preview", "status": "PASS", "evidence": "review-17"},
  "validation": {
    "open": {"target": "R7@preview", "status": "PASS", "evidence": "capture-open"},
    "closed": {"target": "R7@preview", "status": "FAIL", "evidence": "capture-closed"}
  },
  "cause": {"kind": "implementation", "issue": "closed/reset", "basis": "状态跟踪显示切换时无条件设为展开"}
}
```

主控从获准的外部观察者、测试工具或已核对的原始记录取得索引。可以复用同一份记录，避免重复取证。
索引与报告分别提供。只给报告、旧式自由文本或来源无法核实，均保留 UNKNOWN。不得照抄开发结论补造索引。
`signal` 用必验编号，评审用 `null`。`method` 区分 `review`、`replay`、`record` 和 `recompute`。

```json
{
  "review-17": {"baseline":"req-7@r1","target":"R7@preview","signal":null,"method":"review","source":"review-17.md 第 2 节","observed":"检查切换处理，无阻断项","status":"PASS"},
  "capture-open": {"baseline":"req-7@r1","target":"R7@preview","signal":"open","method":"replay","source":"run-8 00:03","observed":"展开后切换仍展开","status":"PASS"},
  "capture-closed": {"baseline":"req-7@r1","target":"R7@preview","signal":"closed","method":"replay","source":"run-8 00:09","observed":"收起后切换变为展开","status":"FAIL"}
}
```

```sh
node "$SPEC_DRIVEN_DEV_SKILL_DIR/scripts/check-delivery.mjs" "$checkpoint" "$report" "$current_target" "$observations"
```

脚本只读，输出 JSON。它检查基线、目标标识、原定编号覆盖、证据字段和返工条件。
它核对证据编号、基线、目标、场景、取证方式及结论。相符的失败观察优先于通过声明，其他不一致先补证。
主控仍须核实来源、原始记录、人员独立性、因果关系和权限。索引本身不是签名，拥有两边写权限的执行者仍能伪造记录。
自动放行需要外部受信服务提供只读索引和独立授权。本检查只给出本次验收判定，不授予发布权。
`cause` 仅在已有确证失败并定位根因时填写。`issue` 固定为场景与失败现象，
`basis` 用稳定的根因证据描述。换路径、改措辞、重启会话或仅换构建号都不算新证据。

| 退出码 | 主控动作 |
|---|---|
| 0 · `pass` | 本项检查通过。所有前置条件与人工 gate 也满足后，才标 `done` |
| 2 · `rework` | 已定位且可申请自动回退。按下文核权并保存历史后，执行回退 |
| 3 · `collect` | UNKNOWN。保持未完成，补最小缺证项，缺授权或环境不可用时写 `blocked:<reason>`，不耗返工次数 |
| 3 · `confirm / clarify / blocked` | 保留 FAIL 和未验证项。等待原有人工裁决、澄清，或报告阻塞原因 |
| 1 或其他异常 | 输入、工具或历史不可用。修复记录后重查，不得以旧报告放行 |

确认的当前版本失败优先于其他缺证项。错误版本的成功与失败均不能用于裁决当前版本。
历史最终报告缺失时重新取证。旧检查点缺字段时从原始需求和 Decision Log 重建，无法确认剩余次数
时停自动返工并说明缺口。不能直接清零。

## 回到最早有证据的根因

| 根因 `cause.kind` | 下一步 |
|---|---|
| `requirement` | 2 · `clarification`，目标矛盾或超范围时先问用户 |
| `model` | 3 · `modeling`，重核实体、状态或不变量 |
| `plan` | 5 · `plan`，仅 Epic 模块边界或契约有误，重跑对应校验和步骤 6 |
| `spec` | 7 · `tech-spec`，已明确目标在规格中有遗漏或偏差 |
| `test` | 8 · `test-design-and-implementation`，必需场景未约束、断言错误或错误实现仍能通过 |
| `implementation` | 9 · `feature-implementation`，已确认规则正确且实现偏离 |

根因不明先查证。有多项失败时保留全部证据，选最早的已证实依赖，不顺手扩范围。
验收失败也可能要改规格，评审失败也可能要补测试。不得靠放松预期、删除用例或重写旧结论通过。

1. Standard 保留各人工 gate。Auto 仅在原范围、既有授权和所有升级边界允许时执行。
   输出 `rework` 不授予写入、派生、发布或生产操作权限。缺授权等必要条件时先停止派发。
2. 同一基线最多自动跨阶段返工 **2 次**，所有模块共享。回退前主控把 `nextHistory` 写回
   `Rework History`，记下目标阶段、失败依据和下一动作，再将状态置为 `blocked-upstream:<目标>`。
   同一决策只登记一次。恢复时先核对在途记录，继续原动作，不重复派发。
   更早阶段的 `blocked-upstream`、编排审查和机械校验引发的自动跨阶段回退也按同一预算登记
   `{"issue":"…","basis":"…"}`，沿用原有合法目标。阶段内审查轮数仍由原协议控制，不重复计入。
3. 同一问题没有新根因证据、已用两次、授权不足或需要产品取舍时，停止自动返工。给出阻塞原因、
   已尝试内容和需要裁决的一个问题。补证、重读检查点和验证结果本身不扣次数。
4. 按 [复用规则](reuse.md) 只使目标与受影响的下游失效。修复后重做必要阶段，重放失败场景
   和对照，重新执行第 10 步。两次修复后的有效 PASS 仍可正常交付。
