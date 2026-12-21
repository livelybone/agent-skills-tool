# 根据证据选择门禁

先核对项目承诺、实际范围、文件分母和可复现的当前基线。未获准修改时只报告差距。
缺少基线时先做观测，给出能区分可靠与失效的样例和建议依据，不照抄示例数值。

- 比较相同版本、相同文件集合和相同测试入口的结果。总覆盖率可能掩盖关键模块退步。
- 在隔离副本中选一个低于约定阈值的反例和一个符合阈值的对照。
  分别核对测试进程返回值、CI 任务与合并保护。图表颜色不足以证明阻断。
- 区分强制失败阈值与展示分段。Stryker 的 `break` 是前者，`low` 和 `high` 只影响展示。

## 按目录差异化阈值

以下配置只演示语法。按实际工具版本检查选项和路径语义，保留项目已有标准。

### Vitest

Vitest 支持按 glob pattern 设置差异化阈值：

```ts
coverage: {
  thresholds: {
    statements: 80,
    branches: 75,
    functions: 80,
    lines: 80,
    // 按 glob pattern 覆盖
    "src/domain/**": {
      statements: 90,
      branches: 85,
      functions: 90,
      lines: 90,
    },
    "src/utils/**": {
      statements: 70,
      branches: 60,
      functions: 70,
      lines: 70,
    },
  },
},
```

### Jest

Jest 支持目录级阈值：

```ts
coverageThreshold: {
  global: {
    statements: 80,
    branches: 75,
    functions: 80,
    lines: 80,
  },
  // 核心业务逻辑：更严格
  "./src/domain/": {
    statements: 90,
    branches: 85,
    functions: 90,
    lines: 90,
  },
  // 工具函数：可适当放宽
  "./src/utils/": {
    statements: 70,
    branches: 60,
    functions: 70,
    lines: 70,
  },
},
```

### Stryker

Stryker 不支持目录级 `break` 阈值，但可通过多次运行实现：

```json
// stryker.config.critical.json — 核心模块，高阈值
{
  "mutate": ["src/domain/**/*.ts"],
  "thresholds": { "break": 70 }
}

// stryker.config.json — 全局，标准阈值
{
  "mutate": ["src/**/*.ts", "!src/domain/**/*.ts"],
  "thresholds": { "break": 50 }
}
```

对应 CI 中跑两次：

```yaml
      - name: Mutation testing (critical modules)
        run: pnpm stryker run stryker.config.critical.json

      - name: Mutation testing (general)
        run: pnpm stryker run
```

## 阈值调整需要人工确认的场景

以下调整**禁止 AI 自行执行**，必须升级给用户：

- **降低任何阈值**：可能是合理的（如大规模重构后），但必须说明理由
- **排除新目录**：可能是合理的（如纯配置目录），但需确认不是在逃避覆盖
- **关闭变异测试的 `break`**：等于取消门禁，必须有明确理由

## 覆盖率与变异得分的关系

| 覆盖率 | 变异得分 | 解读 |
|--------|---------|------|
| 高 | 高 | 核对是否遗漏关键文件、手动排除或只测到简单路径 |
| 高 | 低 | **危险信号**：代码被执行但断言薄弱，测试在"路过"而非"验证" |
| 低 | 高 | 先对比覆盖率和变异测试的分母，不能推断每个测试都有效 |
| 低 | 低 | 测试严重不足，需系统性补充 |

**高覆盖率 + 低变异得分**是最需要警惕的情况 — 它制造了虚假的安全感。这正是变异测试存在的价值。
