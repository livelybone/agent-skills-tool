# Stryker 变异测试配置

以下示例不授予安装、写入或启动 CI 的权限。只在工具版本和项目约定匹配时采用，保留原有门禁与统计范围。

## 安装

```bash
pnpm add -D @stryker-mutator/core @stryker-mutator/typescript-checker
```

根据测试框架安装对应 runner：

```bash
# Vitest
pnpm add -D @stryker-mutator/vitest-runner

# Jest
pnpm add -D @stryker-mutator/jest-runner
```

## 配置文件

创建 `stryker.config.json`（推荐 JSON 格式，避免额外的 TS 编译开销）：

### Vitest 项目

```json
{
  "$schema": "https://raw.githubusercontent.com/stryker-mutator/stryker/master/packages/core/schema/stryker-schema.json",
  "testRunner": "vitest",
  "checkers": ["typescript"],
  "tsconfigFile": "tsconfig.json",
  "mutate": [
    "src/**/*.{ts,tsx}",
    "!src/**/*.test.{ts,tsx}",
    "!src/**/*.spec.{ts,tsx}",
    "!src/**/*.d.ts",
    "!src/**/index.{ts,tsx}",
    "!src/**/__tests__/**",
    "!src/**/__mocks__/**",
    "!src/**/*.stories.tsx"
  ],
  "reporters": ["html", "clear-text", "json"],
  "htmlReporter": {
    "fileName": "reports/mutation/index.html"
  },
  "jsonReporter": {
    "fileName": "reports/mutation/mutation.json"
  },
  "thresholds": {
    "high": 80,
    "low": 60,
    "break": 50
  },
  "incremental": true,
  "incrementalFile": ".stryker-incremental.json"
}
```

### Jest 项目

```json
{
  "$schema": "https://raw.githubusercontent.com/stryker-mutator/stryker/master/packages/core/schema/stryker-schema.json",
  "testRunner": "jest",
  "jest": {
    "configFile": "jest.config.ts"
  },
  "checkers": ["typescript"],
  "tsconfigFile": "tsconfig.json",
  "mutate": [
    "src/**/*.{ts,tsx}",
    "!src/**/*.test.{ts,tsx}",
    "!src/**/*.spec.{ts,tsx}",
    "!src/**/*.d.ts",
    "!src/**/index.{ts,tsx}",
    "!src/**/__tests__/**",
    "!src/**/__mocks__/**",
    "!src/**/*.stories.tsx"
  ],
  "reporters": ["html", "clear-text", "json"],
  "htmlReporter": {
    "fileName": "reports/mutation/index.html"
  },
  "jsonReporter": {
    "fileName": "reports/mutation/mutation.json"
  },
  "thresholds": {
    "high": 80,
    "low": 60,
    "break": 50
  },
  "incremental": true,
  "incrementalFile": ".stryker-incremental.json"
}
```

## 关键配置说明

### thresholds

```
high: 80   → 变异得分 >= 80% 显示绿色（健康）
low:  60   → 变异得分 >= 60% 显示黄色（警告）
break: 50  → 变异得分 < 50% 则 CI 失败（门禁）
```

数字仅作示例。低于 `break` 时核实 Stryker 的非零退出码未被包装脚本或 CI 策略忽略。

### 静态变异体与增量复用

静态变异体在模块加载时执行，也可能改变真实行为。只有明确权衡过成本和漏检风险才考虑
`ignoreStatic`，并核实所用版本及 `coverageAnalysis` 的要求。
详见 [Stryker 配置](https://stryker-mutator.io/docs/stryker-js/configuration/)。

`incremental` 尝试复用上次结果。它与“只选择本次改动文件”是两个条件。
结果文件缺失时可能跑完整配置范围，先确认预算。
见 [增量模式](https://stryker-mutator.io/docs/stryker-js/incremental/)。

## 运行入口

```json
{
  "scripts": {
    "test:mutation": "stryker run"
  }
}
```

只在仓库已有且核实过范围选择逻辑时使用 `test:mutation:changed`。先验证实际目标分支、
共同基线和差异命令的返回值。排除删除项，按仓库现有规则处理重命名与带特殊字符的路径。
不要把空字符串或未转义的文件列表直接作为 glob 参数。零匹配与无法求差需分别报告。
未配置该命令时，明确选定获准范围再执行或报告缺口。

## 排除低价值文件

下表只供核对候选项。先查实际行为，未经授权不改 `mutate` 范围。

| 类别 | Glob | 原因 |
|------|------|------|
| 纯类型 | `**/*.d.ts`, `**/types.ts` | 无运行时逻辑 |
| 配置 | `*.config.*` | 构建配置，非业务逻辑 |
| Barrel | `**/index.ts`（纯 re-export） | 无逻辑可变异 |
| 常量定义 | 视项目而定 | 先核实是否影响业务行为 |
| 纯 UI 模板 | `**/*.stories.tsx` | Storybook 文件，非业务逻辑 |

## .gitignore

确保以下目录在 `.gitignore` 中：

```
reports/mutation/
.stryker-tmp/
```

增量文件 `.stryker-incremental.json` 位于项目根目录（不在 `reports/mutation/` 内），按项目规则忽略生成物，在 CI 缓存里显式指定位置。不要提交可能含源码的报告。
