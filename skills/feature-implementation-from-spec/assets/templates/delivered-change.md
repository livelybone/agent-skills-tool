# Delivered Change — <feature-name>

## Source Spec
- <TechnicalSpec path or identifier>

## Source Tests
- <test files or suites used for this delivery>

## Source Models
- <docs/models/<scenario>/<name>.md or N/A>

## Baseline Failures
- Target: <版本、工作区、环境、测试命令、执行与跳过数>
- Controls: <正常对照在改前与改后的结果>
- In scope: <failing tests before implementation>
- Out of scope: <pre-existing unrelated failures or none>

## Changed Files
- <implementation files changed>

## Spec Completeness Matrix
| 功能域 | 对应测试 suite | 实现位置 | 状态 | 备注 |
|--------|---------------|---------|------|------|
| <feature/service/component> | <tests/...> | <src/...:line or symbol> | ✅ Production-ready | |

> `Status = Delivered` 时，`对应测试 suite` 不得为空、`-` 或占位文本。

## Upstream Coverage Matrix (增量视图)
> 只列本轮新增或变更的行。全量矩阵在持久文件 `docs/coverage/<scenario>/<name>.md`，机械校验跑的是那个文件。

| Coverage File | upstream 条目 | Scenario ID | spec-ref | Test 位置 | Impl 位置 | 状态 |
|---------------|--------------|-------------|----------|----------|----------|------|
| <docs/coverage/domain/order.md> | <docs/models/...#Anchor> | <verbatim Scenario ID, e.g. S-1> | <verbatim @spec-ref, e.g. Rules> | <tests/...:S-1> | <src/...:symbol> | ✅ |
| <docs/coverage/domain/order.md> | <docs/models/...#Anchor> | <N/A> | <verbatim excluded spec-ref, e.g. Non-Goals> | <-> | <-> | ⚠️ NOT APPLICABLE + <reason> |

> `Test 位置` 用 Scenario ID、`Impl 位置` 用符号名——持久矩阵里行号会随无关编辑腐烂，且脚本只校验行号在文件范围内，指错行不会被发现。
> `⚠️ NOT APPLICABLE` 理由限元信息 / 非功能性约束 / 未来扩展三类；"本轮不实现"不合法。

## Carried-Forward Rows Rechecked
- <本次触及的建模单元 → 复查了哪些结转的历史 ✅ 行、结论；未触及任何建模单元时写 none>

## Validation
- <commands run and results>

## Blockers
- <blocking reason or none>

## Unfinished Items
- <unfinished implementation items or none>

## Residual Risks
- <remaining risks or none>

## Status
- Delivered | Blocked
