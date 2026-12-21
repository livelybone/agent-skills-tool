#!/usr/bin/env bash
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/prompt_protocol.sh"

DETACH_MODE="none"
PREPARED_STATUS_FILE=0
while [[ $# -gt 0 ]]; do
  case "${1:-}" in
    --prepared-status-file)
      PREPARED_STATUS_FILE=1
      shift
      ;;
    --detach=*)
      DETACH_MODE="${1#--detach=}"
      shift
      ;;
    --detach)
      if [[ $# -lt 2 ]]; then
        echo "missing value for --detach (expected auto|tmux|none)" >&2
        exit 2
      fi
      DETACH_MODE="$2"
      shift 2
      ;;
    *)
      break
      ;;
  esac
done

case "$DETACH_MODE" in
  auto|tmux|none)
    ;;
  *)
    echo "unsupported detach mode: $DETACH_MODE (must be auto, tmux, or none)" >&2
    exit 2
    ;;
esac

if [[ $# -lt 3 || $# -gt 4 ]]; then
  echo "usage: $0 [--detach=auto|tmux|none] <runner: codex|claude|crush|opencode> <task-name> <round-number> [workdir]" >&2
  exit 2
fi

RUNNER="$1"
TASK_NAME="$2"
ROUND="$3"
WORKDIR="${4:-$PWD}"
SELF_PATH="$SCRIPT_DIR/$(basename "${BASH_SOURCE[0]}")"

# TASK_NAME 合法性校验：仅允许字母、数字、连字符、下划线、点（但不能是纯 "." 或 ".."）
if [[ ! "$TASK_NAME" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]]; then
  echo "invalid task-name: '$TASK_NAME' (must start with alphanumeric, only contain [a-zA-Z0-9._-])" >&2
  exit 2
fi

# ROUND 必须是正整数
if [[ ! "$ROUND" =~ ^[123]$ ]]; then
  echo "invalid round-number: '$ROUND' (allowed rounds: 1, 2, 3)" >&2
  exit 2
fi

if [[ ! -d "$WORKDIR" ]]; then
  echo "workdir does not exist: $WORKDIR" >&2
  exit 2
fi

# 将 WORKDIR 转为绝对路径
[[ "$WORKDIR" != /* ]] && WORKDIR="$PWD/$WORKDIR"

TASK_DIR="$WORKDIR/.agent-loop/$TASK_NAME"
ROUND_DIR="$TASK_DIR/r$ROUND"
PROMPT_FILE="$TASK_DIR/agent-task.md"
OUTPUT_FILE="$ROUND_DIR/agent-output.md"
LOG_FILE="$ROUND_DIR/agent.log"
STATUS_FILE="$ROUND_DIR/agent-status.txt"

ensure_git_exclude() {
  local git_dir exclude_file

  git_dir="$(git -C "$WORKDIR" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  if [[ -n "$git_dir" ]]; then
    exclude_file="$git_dir/info/exclude"
    if [[ -L "$git_dir/info" || -L "$exclude_file" ]]; then
      echo "Refusing a linked Git exclude path." >&2
      exit 2
    fi
    mkdir -p "$(dirname "$exclude_file")"
    if ! grep -qxF '.agent-loop/' "$exclude_file" 2>/dev/null; then
      echo '.agent-loop/' >> "$exclude_file"
    fi
  fi
}

STATUS_WRITTEN=0

write_status() {
  local value="$1"
  printf '%s\n' "$value" > "$STATUS_FILE"
  STATUS_WRITTEN=1
}

finalize_prelaunch_status() {
  local exit_code=$?
  if [[ ${STATUS_WRITTEN:-0} -eq 0 && $exit_code -ne 0 ]]; then
    write_status "error"
  fi
  exit "$exit_code"
}

case "$RUNNER" in
  codex|claude|crush|opencode)
    ;;
  *)
    echo "unsupported runner: $RUNNER" >&2
    exit 2
    ;;
esac

# No writer may claim a completed or linked round. The detached child
# inherits an empty status created by the parent, never an existing result.
if [[ -L "$WORKDIR/.agent-loop" || -L "$TASK_DIR" || -L "$PROMPT_FILE" || -L "$ROUND_DIR" || -L "$STATUS_FILE" || -L "$OUTPUT_FILE" || -L "$LOG_FILE" ]]; then
  echo "Refusing linked round artifacts" >&2
  exit 2
fi
if [[ "$PREPARED_STATUS_FILE" == 1 ]]; then
  if [[ "$DETACH_MODE" != none || ! -f "$STATUS_FILE" || -s "$STATUS_FILE" || -e "$OUTPUT_FILE" || -e "$LOG_FILE" ]]; then
    echo "Invalid detached round" >&2
    exit 2
  fi
  # Exactly one child may take the reservation created for tmux.
  rmdir "$ROUND_DIR/.awaiting-tmux" || exit 2
  trap finalize_prelaunch_status EXIT
fi
prompt_protocol_validate_prompt_file "$PROMPT_FILE" || exit 2

# Enforce contiguous rounds, and require the controller's disposition
# even when a completed round has lost its output.
for ((i=1; i<ROUND; i++)); do
  prior="$TASK_DIR/r$i"
  if [[ -L "$prior" || -L "$prior/agent-status.txt" || ! -f "$prior/agent-status.txt" ]]; then
    echo "Missing or linked prior status: r$i" >&2
    exit 2
  fi
  case "$(< "$prior/agent-status.txt")" in
    done)
      judgment="$prior/agent-judgment.md"
      if [[ ! -f "$prior/agent-output.md" || ! -s "$prior/agent-output.md" || -L "$prior/agent-output.md" ||
            ! -f "$judgment" || ! -s "$judgment" || -L "$judgment" ]] ||
         ! awk '/^propagation-check:[[:space:]]*[^[:space:]]/ { checks++; line=NR }
         /^loop-decision:/ { count++ } END {
           exit !(checks == 1 && line == NR-1 && count == 1 && $0 ~ /^loop-decision: continue[[:space:]]+reason:[[:space:]]*[^[:space:]]/)
         }' "$judgment"; then
        echo "A completed round needs output and a continuing judgment: r$i" >&2
        exit 2
      fi
      ;;
    error) ;;  # A failed attempt uses a round, but has no review to judge.
    *) echo "Prior round r$i is active or has an invalid status" >&2; exit 2 ;;
  esac
done
for ((i=ROUND+1; i<=3; i++)); do
  if [[ -e "$TASK_DIR/r$i" ]]; then
    echo "Cannot insert a round before an existing one" >&2
    exit 2
  fi
done

if [[ "$DETACH_MODE" == "auto" ]]; then
  if command -v tmux >/dev/null 2>&1; then
    DETACH_MODE="tmux"
  else
    DETACH_MODE="none"
  fi
fi

if [[ "$DETACH_MODE" == "tmux" ]]; then
  if ! command -v tmux >/dev/null 2>&1; then
    echo "tmux not found: detach=tmux unavailable" >&2
    exit 2
  fi

  if [[ -e "$OUTPUT_FILE" || -e "$LOG_FILE" || -e "$STATUS_FILE" ]]; then
    echo "round $ROUND already has artifacts under $ROUND_DIR" >&2
    exit 2
  fi

  mkdir "$ROUND_DIR"
  : > "$STATUS_FILE"
  trap finalize_prelaunch_status EXIT
  ensure_git_exclude
  mkdir "$ROUND_DIR/.awaiting-tmux"

  DETACH_SESSION="agent-loop-${TASK_NAME//[^a-zA-Z0-9_.-]/-}-r${ROUND}-$$"
  detach_args=("$SELF_PATH" "--prepared-status-file" "$RUNNER" "$TASK_NAME" "$ROUND" "$WORKDIR")
  DETACH_CMD="$(printf '%q ' "${detach_args[@]}")"
  if ! tmux new-session -d -s "$DETACH_SESSION" "cd $(printf '%q' "$WORKDIR") && exec ${DETACH_CMD% }"; then
    write_status "error"
    exit 1
  fi
  trap - EXIT
  echo "detached:$DETACH_SESSION"
  exit 0
fi

if [[ "$PREPARED_STATUS_FILE" == 0 ]]; then
  mkdir "$ROUND_DIR" || exit 2
  : > "$STATUS_FILE"
fi

finalize_status() {
  local exit_code=$?
  if [[ ${STATUS_WRITTEN:-0} -eq 0 ]]; then
    if [[ $exit_code -eq 0 ]]; then
      write_status "done"
    else
      write_status "error"
    fi
  fi
  exit "$exit_code"
}

trap finalize_status EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

ensure_git_exclude

run_codex() {
  # 预清空输出文件，与 claude/crush/opencode 的 > 重定向行为对称
  : > "$OUTPUT_FILE"
  (
    cd "$WORKDIR" || return 1
    codex exec \
      --sandbox read-only --ephemeral --no-subagents --disable multi_agent_v2 \
      --disable apps --disable plugins --disable browser_use --disable in_app_browser \
      -c 'approval_policy="never"' -c 'web_search="disabled"' \
      -C "$WORKDIR" \
      -o "$OUTPUT_FILE" \
      - < "$PROMPT_FILE"
  ) > "$LOG_FILE" 2>&1
}

run_claude() {
  (
    cd "$WORKDIR" || return 1
    claude -p --restricted --permission-mode dontAsk --tools Read,Glob,Grep \
      --strict-mcp-config --no-session-persistence --output-format text < "$PROMPT_FILE"
  ) > "$OUTPUT_FILE" 2> "$LOG_FILE"
}

run_crush() {
  (
    cd "$WORKDIR" || return 1
    crush run -q -c "$WORKDIR" < "$PROMPT_FILE"
  ) > "$OUTPUT_FILE" 2> "$LOG_FILE"
}

run_opencode() {
  (
    cd "$WORKDIR" || return 1
    opencode run < "$PROMPT_FILE"
  ) > "$OUTPUT_FILE" 2> "$LOG_FILE"
}

# Runner names have already been allowlisted. A successful CLI exit
# without a response is a missing review, not a completed one.
if "run_$RUNNER" && [[ -s "$OUTPUT_FILE" ]] && grep -q '[^[:space:]]' "$OUTPUT_FILE"; then
  write_status "done"
  echo "done"
  exit 0
fi
write_status "error"
echo "error"
exit 1
