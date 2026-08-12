# 风险分级标准

Risk 回答“如果实现或测试出错，后果有多严重”，与 Complexity（实现结构有多复杂）
正交。不得因为改动行数少、复杂度低或已有测试多而自动降为 Normal。

## 判据

`High` 要求两个条件**同时成立**：

1. **不可逆**：修好代码之后损害仍然存在——无法通过回滚、重跑或重新部署消除。
2. **越界**：后果落在本次改动的开发者之外，落到真实用户、真实资金、真实持久化数据或
   真实凭据上。

任一条不成立即为 `Normal`。这是一条 AND gate，不是主题清单：判定必须逐条回答这两个
问题，不得因为改动"看起来属于敏感领域"就直接下结论。

## 典型 High（判据的实例，不是可勾选清单）

- 资金、计费、交易、订单执行、资产数量——错误划账无法靠改代码收回。
- 认证、授权、租户隔离、密钥、真实用户隐私数据——泄露后无法收回。
- 不可逆持久化操作——生产数据删除、迁移、无备份覆盖写、恢复语义。

## 明确不构成 High

| 情形 | 缺哪个条件 |
|------|-----------|
| 并发、幂等、重试、补偿 | 描述的是实现结构复杂度，归 Complexity；仅当失败确实重复产生不可逆越界副作用时才升级 |
| 对外契约、向后兼容性 | 不可逆不成立——可版本回退或加兼容层，后果有界 |
| "代码最终会部署到生产" | 恒真条件，不构成信号；要看这次改动本身能造成什么不可逆后果 |
| 生产环境的布局、文案、样式错误 | 越界成立但可逆，改回即恢复 |
| 本地或测试环境数据被破坏 | 可能不可逆但不越界，代价止于重建环境 |

状态转换、内部接口、复杂业务规则本身都不是信号；只有它们出错会造成上述不可逆且越界的
后果时才升级。

测试场景中的 `[CRITICAL]` 表示测试优先级，不等于模块 `Risk Level = High`；模块 Risk
仍按失败后果判定。

## 判定与证据

Orchestrator 在 Intake、Epic Plan 和范围变化后分别判定 Risk，并记录：

```text
Risk Level: Normal | High
Risk Evidence: <两条判据各自成立/不成立的理由，锚定到具体文件、规则或数据流；不得只写领域名词>
```

Risk 必须从 requirement、模型、plan、现有代码和外部契约派生，不允许由调用方随意传入
一个低风险值。

**证据不足时的默认值**：信息不足**不自动**判为 High。只有当缺失的信息恰好指向"无法排除
不可逆且越界的后果"时才按 High，并写明缺的是哪一条证据。泛泛的上下文缺失按 Normal，
补齐证据后重判。这条默认值由「失效规则」一节兜底：判轻后重判会作废实际档位低于
`cross-agent` 的审查记录，代价有界且可检测。

## Review Executor Overlay

Risk 的作用是**抬高档位下限**，不改变阶段顺序，也不能下调档位。完整求值顺序见
`guides/review.md`（唯一真源）。

- Assurance = Strict：所有阶段 `cross-agent`，Risk 不再额外抬升。
- Assurance = Adaptive + High Risk：
  - `test-design-and-implementation` 阶段必须 `cross-agent`。
  - `feature-implementation` 阶段必须 `cross-agent`。
  - `modeling` 与 `tech-spec` 阶段仍按 Complexity 派生档位。
- Assurance = Adaptive + Normal Risk：所有阶段按 `guides/complexity.md` 派生档位。
- Epic Plan Review 恒定 `cross-agent`；建模豁免审查恒定不低于 `subagent`（**仅 Adaptive**；宿主无可用 subagent 时可降为 `self` 并留痕。Strict 下沿用规则 2 为 `cross-agent` 且不可降档）。

`Review Runner Policy = manual-only` 不构成不审查的理由。被本规则抬到 `cross-agent`
但缺少授权时，按 `guides/review.md` 降为 `subagent` 并留痕。两项例外不可降档，必须阻塞
或升级：`Assurance = Strict`（用户显式索要最高强度，静默降档等于交付名义 Strict）与
Epic Plan Review。

## 失效规则

范围、接口、持久化行为、权限边界、外部副作用或部署目标变化时必须重新判定 Risk。
Normal → High 会使已完成的 test / implementation 阶段中**实际档位低于 `cross-agent`**
的审查记录失效，必须以 `cross-agent` 档重审；内容产物是否仍可复用按 `guides/reuse.md`
单独判断。
