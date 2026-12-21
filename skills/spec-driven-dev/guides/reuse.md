# 阶段增量复用

复用用于恢复同一 Requirement Baseline 的已批准阶段，只重新执行输入已变化的部分。它
不是跳过质量 gate，也不允许拿另一个任务的 artifact 冒充当前输入。

## 输入签名

每个内容阶段在 `StageHandoff` 与 `StageResult` 中记录同一个 `Input Signature`。签名至少
覆盖：

- Requirement Baseline 标识及内容摘要。
- `Source Artifacts` 的路径与内容摘要。
- 当前 Risk Level；Test 与 Implementation 阶段还要包含 Risk Evidence。
- Allowed Write Scope 内的代码基线：Git revision，以及该 scope 的未提交 diff 摘要。

可用 `git hash-object <file>` 计算文件摘要；scope 存在未提交改动时，对
`git diff -- <scope>` 与 `git diff --cached -- <scope>` 的输出计算 SHA-256。签名算法和
输入清单必须写入 handoff，不能只保存一个无法解释的 hash。`git diff` 不包含未跟踪文件；
还必须读取 `git status --porcelain -- <scope>`，并单独 hash 其中未跟踪的范围内文件。

## 复用判定

进入内容阶段前按顺序检查：

1. Requirement Baseline ID 相同。
2. artifact、StageResult 与对应 Review Result 都存在。
3. 当前输入签名与 StageResult 记录完全一致。
4. StageResult 为 `done`，没有 blocker、failed validation 或 unfinished in-scope item。
5. 当前 worker contract 没有使旧产物失效的 breaking change。

全部满足时内容阶段标记 `reused`，不得启动新的 worker。任一不满足则标记
`stale:<reason>`，从该阶段重新执行。

旧 checkpoint 若缺少 Requirement Baseline ID、Input Signature、Complexity 或 Risk，
不得直接自动复用。Orchestrator 可从原 requirement、artifact 和 scoped diff 重建一次签名
并写迁移 Decision Log；证据无法重建时按 stale 处理。

## Review 复用

内容复用与 Review 复用分开判断。判据是**档位是否仍然够用**，不再是「执行过还是跳过」——
`skipped` 已不是合法值（见 `guides/review.md`）。

复用规则，按顺序求值：

- artifact 内容变化：原审查一律 stale，必须重审。
- review prompt 变化：原审查一律 stale。
- 内容与 prompt 均未变化：按当前条件重新派生本阶段应有档位 `required`，与
  `WorkflowCheckpoint.Review Results` 中记录的原档位 `recorded` 比较：
  - `recorded` 独立性 ≥ `required` → 可复用原审查记录，保持原
    `<executor>:<path>` 条目不变。
  - `recorded` 独立性 < `required` → stale，必须以 `required` 档重审。

档位独立性排序：`cross-agent` > `subagent` > `self`。

因此下列条件变化会使已有审查记录失效（内容仍可能独立复用）：

- Assurance 变为 Strict：所有低于 `cross-agent` 的记录失效。
- Risk 变为 High：test / implementation 阶段低于 `cross-agent` 的记录失效。
- Complexity 上调（如 Simple → Medium）：低于新档位的记录失效。

反向变化（档位要求下降）不触发重审——已有的更高档位记录天然满足更低要求。

原记录因缺少授权而合法降档（`Review Downgrade Reason` 非 `none`）时，若本次授权已补齐，
按上述比较照常处理：降档记录的 `recorded` 就是它实际使用的档位，不因「当初有理由」而
豁免。

`cross-agent` 档的轮次仍完全由 `multi-agent-loop` 控制；本 guide 不增加轮次规则。

## 失效传播

- Modeling 变化：受影响的 Plan、Spec、Test、Implementation stale。
- Plan 的模块边界或契约变化：受影响模块的 Spec、Test、Implementation stale。
- TechnicalSpec 语义变化：对应 Test、Implementation stale。
- Test 场景、可执行测试或 Red Run 变化：对应 Implementation stale。
- 仅 Decision Log、措辞或路径索引变化且语义、签名不变：下游不失效。

只传播到真实依赖当前变化的阶段，禁止“一处变化，全 Epic 重跑”。

## 留痕

`WorkflowCheckpoint.Reuse Decisions` 使用：

```text
- `<checkpoint-key>`: reused:<stage-result path> input:<signature>
- `<checkpoint-key>`: stale:<reason>
- `<checkpoint-key>`: not-found
```

Decision Log 同步记录复用依据、Review 是否复用及下一 stale 阶段。最终仍运行
适用的 `check-plan-structure.sh`、`check-upstream-coverage.sh` 与 `check-review-results.sh`，
再按 [交付规则](delivery.md) 运行 `check-delivery.mjs`。不得复用旧目标的最终结论，
也不得在续接、模块切换或重算签名时清空同一基线的 `Rework History`。
