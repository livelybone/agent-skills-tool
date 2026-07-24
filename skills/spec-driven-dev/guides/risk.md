# 风险分级标准

Risk 回答“如果实现或测试出错，后果有多严重”，与 Complexity（实现结构有多复杂）
正交。不得因为改动行数少、复杂度低或已有测试多而自动降为 Normal。

## 等级

- `Normal`：失败局限在本地、可逆、不会越权、损坏持久数据、产生资金或外部副作用。
- `High`：满足任一高风险信号，或现有证据不足以排除这些信号。

## High Risk 信号

- 资金、计费、交易、订单执行或资产数量。
- 认证、授权、租户隔离、密钥、隐私或敏感数据。
- 持久化数据完整性、迁移、删除、不可逆写入或恢复语义。
- 并发、幂等、重试、补偿，且失败可能重复产生外部副作用。
- 对外契约或向后兼容性，破坏后会影响其他服务或已发布客户端。
- 生产部署、安全、合规或审计边界。

单纯存在状态转换或内部接口不自动等于 High；只有非法转换或契约破坏会造成上述实质
后果时才升级。

测试场景中的 `[CRITICAL]` 表示测试优先级，不等于模块 `Risk Level = High`；模块 Risk
仍按失败后果判定。

## 判定与证据

Controller 在 Intake、Epic Plan 和范围变化后分别判定 Risk，并记录：

```text
Risk Level: Normal | High
Risk Evidence: <命中的信号及具体文件/规则；Normal 时说明为何后果局限且可逆>
```

Risk 必须从 requirement、模型、plan、现有代码和外部契约派生，不允许由调用方随意传入
一个低风险值。证据冲突或信息不足时按 High。

## Review Overlay

- Assurance = Strict：所有 Review 执行，Risk 不再增加或减少阶段。
- Assurance = Adaptive + High：
  - Test Review 必须 `executed`。
  - Implementation Review 必须 `executed`。
  - Modeling Review 与 Spec Review 仍按 Complexity 判断。
- Assurance = Adaptive + Normal：所有 Review 按 `guides/complexity.md` 判断。
- Modeling Exemption Review 与 Epic Plan Review 始终执行。

`Review Runner Policy = manual-only` 不构成跳过理由。若 Review 被本规则强制但没有
cross-agent 授权，workflow 必须阻塞或升级。

## 失效规则

范围、接口、持久化行为、权限边界、外部副作用或部署目标变化时必须重新判定 Risk。
Normal → High 会使已有 Test / Implementation Review skip 失效；内容产物是否仍可复用
按 `guides/reuse.md` 单独判断。
