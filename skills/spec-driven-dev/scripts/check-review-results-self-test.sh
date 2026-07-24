#!/usr/bin/env bash

set -eo pipefail

CHECK_SCRIPT="${1:-}"
if [[ -z "$CHECK_SCRIPT" || ! -x "$CHECK_SCRIPT" ]]; then
  echo "Usage: $0 <executable-check-review-results.sh>" >&2
  exit 1
fi

TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT
cd "$TEST_DIR"
failures=0

make_checkpoint() {
  local mode="$1" assurance="$2" worker="$3" reviewer="$4"
  local scope="$5" complexity="$6" risk="$7" stage_key="$8" review_value="$9"
  cat <<EOF
# Workflow Checkpoint
**Run Mode**: $mode
**Assurance Profile**: $assurance
**Worker Execution Policy**: $worker
**Review Runner Policy**: $reviewer
**Scope**: $scope
**Complexity**: $complexity
**Risk Level**: $risk
**Risk Evidence**: self-test evidence
**Modeling Status**: models-ready
**Stage Results**:
- \`$stage_key\`: stage-result.md
**Review Results**:
${review_value}
**Context Summary**:
- test
EOF
}

run_case() {
  local name="$1" expected="$2" content="$3" actual
  printf '%s\n' "$content" > checkpoint.md
  set +e
  "$CHECK_SCRIPT" --checkpoint checkpoint.md >/dev/null 2>&1
  actual=$?
  set -e
  if [[ "$actual" == "$expected" ]]; then
    echo "PASS [$name] exit=$actual"
  else
    echo "FAIL [$name] expected=$expected actual=$actual"
    return 1
  fi
}

review_line() {
  printf '%s' "- \`$1\`: $2"
}

run_case "strict executed" 0 "$(make_checkpoint \
  auto strict subagent-allowed cross-agent-allowed single-module Complex High \
  single/feature-implementation \
  "$(review_line single/feature-implementation \
    executed:.agent-loop/impl-review-single/r1/agent-judgment.md)")" || ((failures++))

run_case "auto adaptive skip" 0 "$(make_checkpoint \
  auto adaptive controller-only manual-only single-module Trivial Normal \
  single/tech-spec \
  "$(review_line single/tech-spec 'skipped:Trivial + Normal + controller check')")" ||
  ((failures++))

run_case "strict rejects skip" 3 "$(make_checkpoint \
  standard strict subagent-allowed cross-agent-allowed single-module Simple Normal \
  single/tech-spec \
  "$(review_line single/tech-spec 'skipped:Simple + Normal + forbidden')")" ||
  ((failures++))

modeling_exemption=$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/modeling \
  "$(review_line single/modeling 'skipped:Trivial + Normal + forbidden')")
modeling_exemption=${modeling_exemption/$'**Modeling Status**: models-ready\n'/$'**Modeling Status**: exemption-approved\n'}
run_case "modeling exemption rejects skip" 3 "$modeling_exemption" || ((failures++))

run_case "high risk test rejects skip" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial High \
  single/test-design-and-implementation \
  "$(review_line single/test-design-and-implementation \
    'skipped:Trivial + High + forbidden')")" || ((failures++))

run_case "high risk implementation rejects skip" 3 "$(make_checkpoint \
  standard adaptive subagent-allowed cross-agent-allowed single-module Simple High \
  single/feature-implementation \
  "$(review_line single/feature-implementation 'skipped:Simple + High + forbidden')")" ||
  ((failures++))

run_case "high risk spec may skip" 0 "$(make_checkpoint \
  standard adaptive controller-only manual-only single-module Trivial High \
  single/tech-spec \
  "$(review_line single/tech-spec 'skipped:Trivial + High + manual check')")" ||
  ((failures++))

run_case "manual-only rejects executed" 3 "$(make_checkpoint \
  standard adaptive controller-only manual-only single-module Medium Normal \
  single/tech-spec \
  "$(review_line single/tech-spec \
    executed:.agent-loop/spec-review-single/r1/agent-judgment.md)")" || ((failures++))

run_case "epic plan rejects skip" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed epic Medium Normal \
  _workflow/plan \
  "$(review_line _workflow/plan 'skipped:Medium + Normal + forbidden')")" ||
  ((failures++))

run_case "clarification exempt" 0 "$(make_checkpoint \
  auto adaptive controller-only manual-only single-module Simple Normal \
  single/clarification '')" || ((failures++))

run_case "missing review" 2 "$(make_checkpoint \
  standard adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/tech-spec '')" || ((failures++))

run_case "skip metadata mismatch" 3 "$(make_checkpoint \
  standard adaptive controller-only manual-only single-module Trivial Normal \
  single/tech-spec \
  "$(review_line single/tech-spec 'skipped:Simple + Normal + mismatch')")" ||
  ((failures++))

duplicate_content=$(make_checkpoint \
  standard adaptive controller-only manual-only single-module Trivial Normal \
  single/tech-spec \
  "$(review_line single/tech-spec 'skipped:Trivial + Normal + first')
$(review_line single/tech-spec 'skipped:Trivial + Normal + second')")
run_case "duplicate review" 3 "$duplicate_content" || ((failures++))

missing_assurance=$(make_checkpoint \
  standard adaptive controller-only manual-only single-module Trivial Normal \
  single/clarification '')
missing_assurance=${missing_assurance/$'**Assurance Profile**: adaptive\n'/}
run_case "missing assurance" 3 "$missing_assurance" || ((failures++))

invalid_risk=$(make_checkpoint \
  standard adaptive controller-only manual-only single-module Trivial Medium \
  single/clarification '')
run_case "invalid risk" 3 "$invalid_risk" || ((failures++))

missing_risk_evidence=$(make_checkpoint \
  standard adaptive controller-only manual-only single-module Trivial Normal \
  single/clarification '')
missing_risk_evidence=${missing_risk_evidence/$'**Risk Evidence**: self-test evidence\n'/}
run_case "missing risk evidence" 3 "$missing_risk_evidence" || ((failures++))

exit "$failures"
