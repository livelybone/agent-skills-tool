# Golden Examples

## Example 1: Delivered

```markdown
# Delivered Change — invoice-export

## Source Spec
- TechnicalSpec: invoice-export

## Source Tests
- tests/invoice-export/service.test.ts
- tests/invoice-export/api.test.ts

## Source Models
- docs/models/domain/invoice-export.md

## Baseline Failures
- In scope: export returns 500, unauthorized role not rejected, timeout requirement not met
- Out of scope: none

## Changed Files
- src/invoice-export/service.ts
- src/invoice-export/api.ts

## Spec Completeness Matrix
| 功能域 | 对应测试 suite | 实现位置 | 状态 | 备注 |
|--------|---------------|---------|------|------|
| CSV export service | tests/invoice-export/service.test.ts | src/invoice-export/service.ts:generateCsv | ✅ Production-ready | |
| Export API auth gate | tests/invoice-export/api.test.ts | src/invoice-export/api.ts:handleExport | ✅ Production-ready | |

## Upstream Coverage Matrix (增量视图)
> 全量矩阵在 `docs/coverage/domain/invoice-export.md`；这里只列本轮新增/变更的行。

| Coverage File | upstream 条目 | Scenario ID | spec-ref | Test 位置 | Impl 位置 | 状态 |
|---------------|--------------|-------------|----------|----------|----------|------|
| docs/coverage/domain/invoice-export.md | docs/models/domain/invoice-export.md#Entity.ExportJob | S-1 | Acceptance Signals | tests/invoice-export/service.test.ts:S-1 | src/invoice-export/service.ts:generateCsv | ✅ |
| docs/coverage/domain/invoice-export.md | docs/models/domain/invoice-export.md#Invariant.ExportJob.1 | S-2 | Interfaces | tests/invoice-export/api.test.ts:S-2 | src/invoice-export/api.ts:handleExport | ✅ |
| docs/coverage/domain/invoice-export.md | docs/models/domain/invoice-export.md#Rel.ExportJob-LegacyPrinter | N/A | Non-Goals | - | - | ⚠️ NOT APPLICABLE + legacy printer integration is a future extension, explicitly out of scope in the model |

## Carried-Forward Rows Rechecked
- docs/models/domain/invoice-export.md 本轮被改动 → 复查结转的 `Derivation.ExportJob.rowCount`、`Invariant.ExportJob.2` 两行，锚点定义未变、实现位置仍有效

## Validation
- `npm test -- tests/invoice-export/service.test.ts tests/invoice-export/api.test.ts` ✅
- `npm run typecheck` ✅

## Blockers
- none

## Unfinished Items
- none

## Residual Risks
- 大文件导出性能只做了本地 smoke 验证，完整压测留给 CI 或 benchmark 流程

## Status
- Delivered
```

## Example 2: Blocked

```markdown
# Delivered Change — approval-notification

## Source Spec
- TechnicalSpec: approval-notification

## Source Tests
- tests/approval-notification/service.test.ts

## Source Models
- docs/models/process/approval-notification.md

## Baseline Failures
- In scope: notification channel mismatch, recipient resolution missing
- Out of scope: none

## Changed Files
- none

## Spec Completeness Matrix
| 功能域 | 对应测试 suite | 实现位置 | 状态 | 备注 |
|--------|---------------|---------|------|------|
| Notification dispatch | tests/approval-notification/service.test.ts | - | ❌ Blocked | spec 未明确通知渠道优先级 |

## Upstream Coverage Matrix (增量视图)
> `Status = Blocked` 时本轮不写回持久矩阵——`❌` 不是持久矩阵的合法状态（脚本只接受 `✅` 或 `⚠️ NOT APPLICABLE + 理由`）。这里记录的是"本该写回但被阻塞"的行。

| Coverage File | upstream 条目 | Scenario ID | spec-ref | Test 位置 | Impl 位置 | 状态 |
|---------------|--------------|-------------|----------|----------|----------|------|
| docs/coverage/process/approval-notification.md | docs/models/process/approval-notification.md#Process.NotificationDispatch | S-1 | Rules | tests/approval-notification/service.test.ts:S-1 | - | ❌ 待写回 |

## Carried-Forward Rows Rechecked
- none（本轮未触及任何建模单元）

## Validation
- `npm test -- tests/approval-notification/service.test.ts` ❌

## Blockers
- spec 未明确 email 与 webhook 的优先顺序，继续实现会固化错误契约

## Unfinished Items
- Notification dispatch 尚未开始实现；需先回退并澄清通知渠道优先级

## Residual Risks
- 当前无法判断 email 与 webhook 的优先顺序，继续实现会固化错误契约

## Status
- Blocked
```

为什么是 `Blocked`：当前阻塞点会直接改变实现语义，不能靠猜测落代码。
