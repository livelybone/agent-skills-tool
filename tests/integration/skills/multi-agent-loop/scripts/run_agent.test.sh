#!/usr/bin/env bash
# Offline integration. No real runner, tmux server, model or repository is used.
set -euo pipefail
umask 077
base="$(cd "$(dirname "$0")/../../../../.." && pwd -P)"
skill="$base/skills/multi-agent-loop"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
scratch="$(cd "$scratch" && pwd -P)"
mkdir "$scratch/bin"
export CAPTURE="$scratch/commands"
cat > "$scratch/bin/codex" <<'FAKE'
#!/usr/bin/env bash
set -eu
printf '%s\n' "$*" >> "$CAPTURE"
cat >/dev/null
if [[ "$1" == exec ]]; then
  while [[ "$1" != -o ]]; do shift; done
  exec > "$2"
fi
if [[ "${RESULT:-}" == fail ]]; then exit 19; fi
if [[ "${RESULT:-}" != empty ]]; then echo 'offline review'; fi
FAKE
cat > "$scratch/bin/tmux" <<'FAKE'
#!/usr/bin/env bash
set -eu
[[ "$1" == new-session ]]
exec bash -c "$5"
FAKE
chmod +x "$scratch/bin/"*
cp "$scratch/bin/codex" "$scratch/bin/claude"
export PATH="$scratch/bin:$PATH"
tool="$skill/scripts/run_agent.sh"
check="$skill/scripts/validate_task.sh"
root="$scratch/checkout sample"
new_case() {
  task="$root/.agent-loop/$1"
  mkdir -p "$task"
  awk '
    /^- 类型：/ {print "- 类型：review"; next}
    /^<在此描述具体任务>/ {print "只读检查导出接口的变更，禁止派生子代理。"; next}
    /^<严重度定义块>/ {
      print "- `[Critical]`：数据丢失"
      print "- `[Major]`：主要操作失败"
      print "- `[Minor]`：局部文字错误"
      print "- `[Info]`：未确认的观察"
      next
    }
    {print}
  ' "$skill/templates/agent-prompt.txt" > "$task/agent-task.md"
}
deny() {
  local before
  before="$(wc -l < "$CAPTURE")"
  if "$@" > "$scratch/stdout" 2> "$scratch/stderr"; then
    echo "Unexpected pass: $*" >&2
    exit 1
  fi
  [[ "$(wc -l < "$CAPTURE")" == "$before" ]]
}
: > "$CAPTURE"
new_case billing
bash "$check" billing "$root"
bash "$tool" codex billing 1 "$root"
grep -q -- '--sandbox read-only' "$CAPTURE"
grep -q -- '--no-subagents --disable multi_agent_v2' "$CAPTURE"
grep -q 'approval_policy="never"' "$CAPTURE"
! grep -Eq 'danger-full-access|bypass-approvals' "$CAPTURE"
[[ "$(< "$task/r1/agent-status.txt")" == done ]]
deny bash "$tool" codex billing 1 "$root"
deny bash "$tool" codex billing 2 "$root"
deny bash "$tool" --skip-judgment-check codex billing 2 "$root"
deny bash "$tool" --allow-round-overflow codex billing 4 "$root"
echo 'loop-decision: terminate  reason: no issue' > "$task/r1/agent-judgment.md"
deny bash "$tool" codex billing 2 "$root"
echo 'loop-decision: continue  reason: reproduce' > "$task/r1/agent-judgment.md"
deny bash "$tool" claude billing 2 "$root"
printf '%s\n' 'propagation-check: no related artifacts' 'loop-decision: continue  reason: reproduce' > "$task/r1/agent-judgment.md"
bash "$tool" claude billing 2 "$root"
grep -q -- '--restricted --permission-mode dontAsk --tools Read,Glob,Grep' "$CAPTURE"
grep -q -- '--strict-mcp-config' "$CAPTURE"
printf '%s\n' 'propagation-check: none' 'loop-decision: continue  reason: verify' > "$task/r2/agent-judgment.md"
bash "$tool" --detach=tmux codex billing 3 "$root"
[[ "$(< "$task/r3/agent-status.txt")" == done ]]
deny bash "$tool" codex billing 4 "$root"
deny bash "$tool" codex billing 999999999999999999999 "$root"
new_case unclaimed
mkdir "$task/r1"
: > "$task/r1/agent-status.txt"
deny bash "$tool" --prepared-status-file codex unclaimed 1 "$root"
new_case redirected
ln -s "$scratch" "$task/r1"
deny bash "$tool" codex redirected 1 "$root"
new_case incomplete
deny bash "$tool" codex incomplete 2 "$root"
RESULT=empty bash "$tool" codex incomplete 1 "$root" && exit 1
[[ "$(< "$task/r1/agent-status.txt")" == error ]]
RESULT=fail bash "$tool" codex incomplete 2 "$root" && exit 1
[[ "$(< "$task/r2/agent-status.txt")" == error ]]
new_case broken
sed '/禁止派生子代理、联网/d' "$task/agent-task.md" > "$scratch/edit"
mv "$scratch/edit" "$task/agent-task.md"
deny bash "$check" broken "$root"
deny bash "$tool" codex broken 1 "$root"
[[ "$(wc -l < "$CAPTURE" | tr -d ' ')" == 5 ]]
echo 'PASS: offline runner, permission flags, output, immutable rounds, judgments and template'
