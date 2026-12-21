#!/usr/bin/env bash
# Validate that content Stage Results have policy-compliant Review Results.
#
# Usage:
#   check-review-results.sh --checkpoint <path/to/workflow-checkpoint.md> [--repo-root <dir>]
#   check-review-results.sh --self-test
#
# --repo-root is the base for resolving relative Review Result paths
# (default: $PWD).
#
# Exit codes:
#   0 — all checks pass
#   1 — usage error
#   2 — missing Stage Results, missing Review Results, or a Review Result path
#       that does not resolve to a non-empty file
#   3 — malformed policy or Review Results value

set -eo pipefail

CHECKPOINT=""
SELF_TEST=0
REPO_ROOT="$PWD"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --checkpoint=*) CHECKPOINT="${1#*=}"; shift ;;
    --checkpoint) CHECKPOINT="$2"; shift 2 ;;
    --repo-root=*) REPO_ROOT="${1#*=}"; shift ;;
    --repo-root) REPO_ROOT="$2"; shift 2 ;;
    --self-test) SELF_TEST=1; shift ;;
    -h|--help)
      sed -n '2,/^$/{s/^# //;s/^#//;p;}' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"
if [[ "$SELF_TEST" == "1" ]]; then
  exec "$SCRIPT_DIR/check-review-results-self-test.sh" "$SCRIPT_DIR/check-review-results.sh"
fi

if [[ -z "$CHECKPOINT" || ! -f "$CHECKPOINT" ]]; then
  echo "Usage: $0 --checkpoint <workflow-checkpoint.md>" >&2
  exit 1
fi

extract_field() {
  local field="$1"
  grep -E "^\*\*${field}\*\*:[[:space:]]*" "$CHECKPOINT" |
    head -n 1 |
    sed -E "s/^\*\*${field}\*\*:[[:space:]]*//" || true
}

extract_section() {
  local heading="$1"
  awk -v heading="$heading" '
    $0 == heading { in_section=1; next }
    in_section && /^\*\*/ { exit }
    in_section { print }
  ' "$CHECKPOINT"
}

extract_keys() {
  grep -E '^- `[^`]+`:' | sed -E 's/^- `([^`]+)`:.*$/\1/'
}

run_mode=$(extract_field "Run Mode")
assurance=$(extract_field "Assurance Profile")
worker_policy=$(extract_field "Worker Execution Policy")
review_policy=$(extract_field "Review Runner Policy")
complexity=$(extract_field "Complexity")
risk=$(extract_field "Risk Level")
risk_evidence=$(extract_field "Risk Evidence")
modeling_status=$(extract_field "Modeling Status")
scope=$(extract_field "Scope")

to_lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

run_mode_lower=$(to_lower "$run_mode")
assurance_lower=$(to_lower "$assurance")
worker_policy_lower=$(to_lower "$worker_policy")
review_policy_lower=$(to_lower "$review_policy")
complexity_lower=$(to_lower "$complexity")
risk_lower=$(to_lower "$risk")
modeling_status_lower=$(to_lower "$modeling_status")
scope_lower=$(to_lower "$scope")

case "$run_mode_lower" in
  standard|auto) run_mode="$run_mode_lower" ;;
  *) echo "Invalid or missing Run Mode in checkpoint" >&2; exit 3 ;;
esac
case "$assurance_lower" in
  adaptive|strict) assurance="$assurance_lower" ;;
  *) echo "Invalid or missing Assurance Profile in checkpoint" >&2; exit 3 ;;
esac
case "$worker_policy_lower" in
  subagent-allowed|orchestrator-only) worker_policy="$worker_policy_lower" ;;
  *) echo "Invalid or missing Worker Execution Policy in checkpoint" >&2; exit 3 ;;
esac
case "$review_policy_lower" in
  cross-agent-allowed|manual-only) review_policy="$review_policy_lower" ;;
  *) echo "Invalid or missing Review Runner Policy in checkpoint" >&2; exit 3 ;;
esac
case "$complexity_lower" in
  trivial) complexity_label="Trivial" ;;
  simple) complexity_label="Simple" ;;
  medium) complexity_label="Medium" ;;
  complex) complexity_label="Complex" ;;
  *) echo "Invalid or missing Complexity in checkpoint" >&2; exit 3 ;;
esac
case "$risk_lower" in
  normal) risk_label="Normal"; risk="normal" ;;
  high) risk_label="High"; risk="high" ;;
  *) echo "Invalid or missing Risk Level in checkpoint" >&2; exit 3 ;;
esac
if [[ -z "$risk_evidence" || "$risk_evidence" == \<* || "$(to_lower "$risk_evidence")" == "none" ]]; then
  echo "Invalid or missing Risk Evidence in checkpoint" >&2
  exit 3
fi
case "$modeling_status_lower" in
  models-ready|exemption-approved|modeling-blocked) modeling_status="$modeling_status_lower" ;;
  *) echo "Invalid or missing Modeling Status in checkpoint" >&2; exit 3 ;;
esac
# Fail closed: an unrecognized Scope must not silently fall through to
# single-module, which would disable the Epic Plan Review floor entirely.
case "$scope_lower" in
  epic) scope="epic" ;;
  single-module) scope="single-module" ;;
  *) echo "Invalid or missing Scope in checkpoint" >&2; exit 3 ;;
esac

stage_keys=$(extract_section "**Stage Results**:" | extract_keys || true)
review_lines=$(extract_section "**Review Results**:" | grep -E '^- `[^`]+`:' || true)

if [[ -z "$stage_keys" ]]; then
  echo "No Stage Results entries found in checkpoint" >&2
  exit 2
fi

get_review_value() {
  local expected_key="$1"
  printf '%s\n' "$review_lines" |
    sed -n -E 's/^- `([^`]+)`: (.*)$/\1	\2/p' |
    awk -F'\t' -v expected="$expected_key" '$1 == expected { print $2 }'
}

# Review Executor tiers, ordered by independence. See guides/review.md.
executor_rank() {
  case "$1" in
    self) printf '0' ;;
    subagent) printf '1' ;;
    cross-agent) printf '2' ;;
    *) printf -- '-1' ;;
  esac
}

executor_name() {
  case "$1" in
    0) printf 'self' ;;
    1) printf 'subagent' ;;
    2) printf 'cross-agent' ;;
    *) printf 'unknown' ;;
  esac
}

# Derive the minimum required tier for a stage, then apply the authorization
# ceilings that guides/review.md allows as legal downgrades.
validate_review_value() {
  local key="$1" value="$2"
  local executor rank required=0 no_downgrade=0

  if [[ ! "$value" =~ ^(cross-agent|subagent|self):[^[:space:]]+$ ]]; then
    echo "Malformed Review Results entry for key: $key" >&2
    echo "  expected <cross-agent|subagent|self>:<review-result-path>, got: $value" >&2
    return 3
  fi
  executor="${value%%:*}"
  rank=$(executor_rank "$executor")

  # Floor 1 — Complexity contribution (guides/complexity.md).
  case "$complexity_lower" in
    medium|complex) required=2 ;;
    simple) required=1 ;;
    trivial) required=0 ;;
  esac

  # Floor 2 — Modeling Exemption Review: subagent floor, Complexity does not apply.
  if [[ "$modeling_status" == "exemption-approved" && "$key" == */modeling ]]; then
    required=1
  fi

  # Floor 3 — High Risk raises test/implementation to cross-agent.
  if [[ "$risk" == "high" ]] &&
    [[ "$key" == */test-design-and-implementation || "$key" == */feature-implementation ]]; then
    required=2
  fi

  # Floor 4 — Strict raises every stage to cross-agent and forbids downgrade.
  # Silently downgrading a user-requested Strict run would deliver a workflow
  # that is nominally strict but is not; block instead.
  if [[ "$assurance" == "strict" ]]; then
    required=2
    no_downgrade=1
  fi

  # Floor 5 — Epic Plan Review is cross-agent and not downgradable.
  if [[ "$scope" == "epic" && "$key" == */plan ]]; then
    required=2
    no_downgrade=1
  fi

  # Ceiling — an executor the workflow was never authorized to use.
  if [[ "$review_policy" == "manual-only" && "$executor" == "cross-agent" ]]; then
    echo "Review Runner Policy 'manual-only' cannot use cross-agent executor: $key" >&2
    return 3
  fi
  if [[ "$worker_policy" == "orchestrator-only" && "$executor" == "subagent" ]]; then
    echo "Worker Execution Policy 'orchestrator-only' cannot use subagent executor: $key" >&2
    return 3
  fi

  # Legal downgrades from missing authorization.
  if [[ "$no_downgrade" == "0" ]]; then
    if [[ "$review_policy" == "manual-only" && "$required" -gt 1 ]]; then
      required=1
    fi
    # The worker policy only controls native subagents. A cross-agent
    # review remains mandatory when its own runner is authorized.
    if [[ "$worker_policy" == "orchestrator-only" && "$required" -eq 1 ]]; then
      required=0
    fi
  fi

  if [[ "$rank" -lt "$required" ]]; then
    echo "Review Executor '$executor' below required tier '$(executor_name "$required")' for key: $key" >&2
    return 3
  fi

  # Evidence existence. Without this the tier check only proves a well-formed
  # string was typed into the checkpoint — a path pointing at nothing passes
  # the regex and yields review evidence that looks compliant and is not.
  # Multiple reviews in one stage join their paths with a comma and no space;
  # subagent / self tiers append a '#<anchor>' fragment that must be stripped
  # before stat.
  local paths segment path resolved
  paths="${value#*:}"

  # Degenerate segments are rejected, never skipped — skipping them is the
  # fail-open shape this whole check exists to close. Empty segments are matched
  # on the raw string rather than by word splitting, because bash drops a
  # trailing empty field and that would leave 'path,' silently accepted.
  if [[ "$paths" == ,* || "$paths" == *, || "$paths" == *,,* ]]; then
    echo "Empty Review Result path segment for key: $key" >&2
    echo "  value: $value" >&2
    return 3
  fi

  local IFS=','
  for segment in $paths; do
    path="${segment%%#*}"
    if [[ -z "$path" ]]; then
      echo "Review Result segment has an anchor but no path for key: $key" >&2
      echo "  segment: $segment" >&2
      return 3
    fi
    if [[ "$path" == /* ]]; then
      resolved="$path"
    else
      resolved="$REPO_ROOT/$path"
    fi
    # -f as well as -s: -s alone is true for a directory.
    if [[ ! -f "$resolved" || ! -s "$resolved" ]]; then
      echo "Review Result path missing, empty, or not a regular file for key: $key" >&2
      echo "  path: $path" >&2
      echo "  resolved against --repo-root: $resolved" >&2
      return 2
    fi
  done
  return 0
}

while IFS= read -r key; do
  [[ -z "$key" || "$key" == */clarification ]] && continue
  matching_values=$(get_review_value "$key")
  if [[ -z "$matching_values" ]]; then
    echo "Missing Review Results entry for Stage Results key: $key" >&2
    exit 2
  fi
  if [[ "$(printf '%s\n' "$matching_values" | wc -l | tr -d '[:space:]')" != "1" ]]; then
    echo "Duplicate Review Results entries for key: $key" >&2
    exit 3
  fi
  validate_review_value "$key" "$matching_values" || exit $?
done <<< "$stage_keys"

exit 0
