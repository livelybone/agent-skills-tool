#!/usr/bin/env bash
# Validate that content Stage Results have policy-compliant Review Results.
#
# Usage:
#   check-review-results.sh --checkpoint <path/to/workflow-checkpoint.md>
#   check-review-results.sh --self-test
#
# Exit codes:
#   0 — all checks pass
#   1 — usage error
#   2 — missing Stage Results or required Review Results
#   3 — malformed policy or Review Results value

set -eo pipefail

CHECKPOINT=""
SELF_TEST=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --checkpoint=*) CHECKPOINT="${1#*=}"; shift ;;
    --checkpoint) CHECKPOINT="$2"; shift 2 ;;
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
  subagent-allowed|controller-only) worker_policy="$worker_policy_lower" ;;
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
case "$scope_lower" in
  epic) scope="epic" ;;
  *) scope="single-module" ;;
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

validate_review_value() {
  local key="$1" value="$2" expected_skip
  if [[ "$value" =~ ^executed:[^[:space:]]+$ ]]; then
    if [[ "$review_policy" == "manual-only" ]]; then
      echo "Review Runner Policy 'manual-only' cannot execute review: $key" >&2
      return 3
    fi
    return 0
  fi

  expected_skip="skipped:${complexity_label} + ${risk_label} + "
  if [[ "$value" != "$expected_skip"* ]]; then
    echo "Malformed or mismatched Review Results entry for key: $key" >&2
    return 3
  fi
  if [[ "$assurance" == "strict" ]]; then
    echo "Strict assurance cannot skip review: $key" >&2
    return 3
  fi
  if [[ "$modeling_status" == "exemption-approved" && "$key" == */modeling ]]; then
    echo "Modeling Exemption Review cannot be skipped: $key" >&2
    return 3
  fi
  if [[ "$scope" == "epic" && "$key" == */plan ]]; then
    echo "Epic Plan Review cannot be skipped: $key" >&2
    return 3
  fi
  if [[ "$risk" == "high" ]] &&
    [[ "$key" == */test-design-and-implementation || "$key" == */feature-implementation ]]; then
    echo "High Risk requires executed Test and Implementation Review: $key" >&2
    return 3
  fi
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
