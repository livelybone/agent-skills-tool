---
name: test-quality-gate
description: 评估或配置 TypeScript 项目 CI 覆盖率、变异测试和阻断阈值。只问做法时给建议。编写具体场景、评审代码或验收业务另选对应技能。
metadata:
  version: 1.2.0
  tags: [testing, ci, coverage, mutation-testing, typescript]
---

# 核对测试质量门禁

先看当前 CI、测试命令、依赖版本、实际运行范围和失败时的退出码。用户只要建议、排查或只读审查时，
在对话中给出当前缺口和验证办法，不安装依赖、不写配置、不触发流水线。

## 1. 复用当前项目

- 从锁文件、`packageManager`、workspace、`package.json` 和已有配置确定包管理器、测试入口、
  Vitest 或 Jest 版本、覆盖率提供者、Stryker 及其 runner。沿用项目既有命令与测试目录。
- 查看实际 CI 入口、继承模板、规则、目标分支、执行目录和产物位置。GitLab CI 优先核对
  `.gitlab-ci.yml` 及其 include，GitHub Actions 检查 `.github/workflows/`。不为套用模板迁移平台。
- 记录基线提交、文件分母、跳过项、真实执行数、存活变异体和当前失败策略。项目不在支持范围内时，
  说明哪些判断仍然适用、哪些配置尚待核实，不生成猜测性的命令。

## 2. 按缺口选择最小改动

| 目标 | 做法 |
|---|---|
| 衡量执行范围 | 用现有 runner 配置覆盖率，确认未被导入的生产文件是否计入，逐项核对分支和行数 |
| 判断断言能否捕获错误 | 选关键规则做有界变异测试，查看存活变异体能否被合法输入区分 |
| 防止退步 | 沿用已批准的阈值和统计口径，缺基线时先建议测量。不得自动降低标准、扩大排除项或静默改分母 |
| 接入现有 CI | 把实际检查命令放进会在目标提交上运行的任务，确保非零退出能阻断。展示报告与阻止合并分别核实 |

例如用户要求给 GitLab CI 的 Vitest 项目提建议，可以先核对当前测试任务是否启用
`coverage.thresholds`，再建议独立的 Stryker 任务与失败阈值。核查 `rules`、`allow_failure`、
产物路径及项目合并要求。只收集覆盖率数字不能证明低于阈值会阻断。

## 3. 验证门禁确实工作

1. 在已授权的隔离环境跑正常对照。核实报告属于目标版本、测试数量非零、关键路径在范围内。
   再用临时副本验证一个确实低于阈值的反例，记录退出码与 CI 如何传播失败。不人为破坏共享分支。
2. 变异测试先选相关模块。缺基线、浅克隆、路径解析失败、空集合、只跳过测试和结果过期要分别说明。
   不把缺少报告写成通过，不在意外空集合时无界回退为全量。全量测试遵守资源与授权约束。
3. 覆盖低时先识别缺失行为。存活变异体先查等价性和输入可达性，不能仅因它是静态变异体就忽略。
   补具体断言交给 `test-design-and-implementation`。无需为了达标测试私有实现或删除有价值用例。

交付说明目标版本、统计范围、实际命令和结果、阻断证据、未验项。区分“本地检查有效”“CI 已运行”
和“合并确实被阻断”。这些均不能替代用户场景验收。

## 按需查阅

示例中的数字与排除项仅供演示。先核对本项目的统计口径、授权和工具版本。
[覆盖率](references/coverage-setup.md) · [Stryker](references/stryker-setup.md) ·
[GitHub Actions 示例](references/ci-templates.md) · [阈值参考](references/thresholds.md)

核对现有工具版本时可查 [Vitest 覆盖率](https://vitest.dev/config/coverage)、
[Stryker 配置](https://stryker-mutator.io/docs/stryker-js/configuration/) 和
[GitLab 覆盖率报告](https://docs.gitlab.com/ci/testing/code_coverage/)。
