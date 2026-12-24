# Changelog

## Unreleased
- `code-review` 0.5.0 asks reviewers of deduplication, idempotency or retry changes to establish identity from the contract, then check both a repeat of the same event and two distinct events with otherwise equal fields.
- Review all 21 skill packages together with their examples, prompts and execution paths. Keep routine guidance short and retain formal contracts only where applicable.
- `spec-driven-dev` 7 requires a separate observation index to confirm delivery. An old three-argument invocation reports unknown. Content delegation no longer cancels an authorized independent review.
- `multi-agent-loop` 4 requires the revised read-only prompt and a recorded decision to continue. Rounds are immutable and limited to three. The runner no longer accepts bypass flags.
- `brainstorming` 2 requires explicit opt-in for non-loopback previews. New preview sessions handle their own stop requests without signaling a PID from an old file.
- `spec-driven-dev` 6.0.0 supports solo delivery by default. `--auto` no longer requires a worker or stage files for routine work. Strict reviews and existing formal checkpoints retain their evidence requirements.
- `modeling-first` 0.6.0, `test-design-and-implementation` 0.4.0 and `feature-implementation-from-spec` 0.4.0 reuse existing contracts and behavioral evidence. Formal handoffs retain traceability and review checks.
- Clarify when to use each of the 21 shared skills. Project instructions may opt into `spec-driven-dev --auto` for defined delivery requests. Single-stage and read-only tasks retain their own scope.
- Distinguish expected failures from passing controls in pre-implementation tests. Separate code review from user acceptance, and keep delegation subject to the host's permissions.
- Limit Figma export and optional compression to the selected files from the current run. Correct Tinify's JPEG background transform and keep private URLs and service error bodies out of logs.
- `code-review` 0.2.0 reviews behavior and regressions across committed and local changes. Optional clone scans include staged, unstaged and untracked paths.
- `validation` 0.1.0 checks user outcomes against the requested build and environment, separating observed failures from missing evidence.
- `spec-driven-dev` 5.2.0 checks both results before completion and limits automatic cross-stage rework to two attempts per requirement baseline.
- modeling-first v0.4.1 and tech-spec-writing / test-design-and-implementation / feature-implementation-from-spec v0.2.1: default standalone worker reviews to `self` unless the request or applicable project instructions explicitly select `subagent` / `cross-agent`; preserve `StageHandoff` precedence and the full review prompt, finding disposition, and repair obligations
- spec-driven-dev v4.3.0: require explicit execution intent; separate Auto interaction from Adaptive/Strict assurance; classify Complexity and Risk independently; force Test/Implementation Review for High Risk work; add input-signature-based stage reuse without duplicating multi-agent-loop round rules
- spec-driven-dev: add「审查纪律」to all 6 cross-agent review prompts + controller rule in `guides/review.md` — reviewers must anchor Critical/Major findings to input materials, unanchorable suggestions demoted to `[Info]`, review-triggered fixes must not expand scope beyond baseline
- `skills/GEMINI.md` v1.4.0: add「八、性能规范」— path-semantics separation (audit replay vs hot-path reads), complexity-vs-data-growth review, profile-before-optimize, cache invalidation rules, complexity-invariant regression tests; distilled from an O(N²) projection-rebuild incident in backtest hot loop
- `skills/GEMINI.md` v1.3.0: add「七、常见失败模式」with paired code anti-examples; drop Memory / Self-Improving sections (dangling `self-improving` skill reference, same contract repeated 3x, daily notes stale since 2026-04); restore 设计原则 / Colocation / 编码前置思维守卫; add「多代理资源安全」(≤10 concurrent subagents, no recursive spawning)
- spec-driven-dev: weaken description trigger — fires only on explicit request for the full SDD workflow or mention of `spec-driven-dev`/`--auto`; bare words like spec/plan/epic no longer trigger
- remove Spec Driven Dev mandate from `skills/GEMINI.md` agent instructions
- batch install: passing a directory without a root `SKILL.md` installs every immediate subdirectory that has one
- add `-r/--remove` to uninstall a skill by name
- align Tinify API key resolution with figma-export token handling
- document `figma-export` preference to implement shadows in code instead of exporting them
- **multi-agent-loop v3.0 (breaking)**: remove `peer` role entirely; restructure workdir so `agent-task.md` is generated once per task at `<task-name>/agent-task.md` and each round's artifacts live in `<task-name>/r<N>/` — guarantees cross-round task consistency by file-system layout. `run_agent.sh` signature becomes `<runner> <task-name> <round-number> [workdir]` (prompt-file and role args dropped); round-cap gate now checks the explicit `<round-number>` with a `--allow-round-overflow` escape; judgment gate scans `<task-name>/r*/` within the same task. `validate_task.sh` drops its role arg. Task-name convention drops the `-r<N>` suffix.
