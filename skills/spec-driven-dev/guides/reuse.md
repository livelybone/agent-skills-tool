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
不得直接自动复用。Controller 可从原 requirement、artifact 和 scoped diff 重建一次签名
并写迁移 Decision Log；证据无法重建时按 stale 处理。

## Review 复用

内容复用与 Review 复用分开判断：

- artifact 内容和 review prompt 未变化，原 Review 为 `executed`：可复用原 judgment。
- 原 Review 为 `skipped`：只有当前 Assurance、Complexity 与 Risk 仍允许跳过时才能复用。
- Assurance 变为 Strict，或 Risk 变为 High 且旧 Test / Implementation Review 被跳过：
  内容可继续评估复用，但必须补做对应 Review。
- artifact 内容变化：原 Review 一律 stale。

Review 轮次仍完全由 `multi-agent-loop` 控制；本 guide 不增加轮次规则。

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
`check-plan-structure.sh`、`check-upstream-coverage.sh` 与 `check-review-results.sh`。
