#!/usr/bin/env bash

set -eo pipefail

CHECK_SCRIPT="${1:-}"
if [[ -z "$CHECK_SCRIPT" || ! -x "$CHECK_SCRIPT" ]]; then
  echo "Usage: $0 <executable-check-review-results.sh>" >&2
  exit 1
fi

TEST_DIR=$(mktemp -d "${TMPDIR:-/tmp}/check-review-results.XXXXXX")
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

as_exemption() {
  printf '%s' "${1/$'**Modeling Status**: models-ready\n'/$'**Modeling Status**: exemption-approved\n'}"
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

JUDGMENT=.agent-loop/impl-review-single/r1/agent-judgment.md
INLINE='docs/spec.md#review'
MISSING=.agent-loop/never-ran/r1/agent-judgment.md
EMPTY=.agent-loop/empty-judgment/r1/agent-judgment.md

# Review Result paths are now checked for existence; create the fixtures the
# passing cases point at. MISSING is deliberately never created.
mkdir -p "$(dirname "$JUDGMENT")" docs "$(dirname "$EMPTY")"
printf '[F1] agent:Major → controller:Major  reason: fixture\n' > "$JUDGMENT"
printf '# spec\n' > docs/spec.md
: > "$EMPTY"

# --- tier floor: Complexity ---------------------------------------------------

run_case "trivial accepts self" 0 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec "self:$INLINE")")" || ((failures++))

run_case "simple rejects self" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Simple Normal \
  single/tech-spec "$(review_line single/tech-spec "self:$INLINE")")" || ((failures++))

run_case "simple accepts subagent" 0 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Simple Normal \
  single/tech-spec "$(review_line single/tech-spec "subagent:$INLINE")")" || ((failures++))

run_case "medium rejects subagent" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/tech-spec "$(review_line single/tech-spec "subagent:$INLINE")")" || ((failures++))

run_case "complex accepts cross-agent" 0 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Complex Normal \
  single/tech-spec "$(review_line single/tech-spec "cross-agent:$JUDGMENT")")" || ((failures++))

# --- tier floor: Assurance = Strict -------------------------------------------

run_case "strict accepts cross-agent" 0 "$(make_checkpoint \
  auto strict subagent-allowed cross-agent-allowed single-module Complex High \
  single/feature-implementation \
  "$(review_line single/feature-implementation "cross-agent:$JUDGMENT")")" || ((failures++))

run_case "strict rejects self" 3 "$(make_checkpoint \
  standard strict subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec "self:$INLINE")")" || ((failures++))

run_case "strict rejects subagent" 3 "$(make_checkpoint \
  standard strict subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec "subagent:$INLINE")")" || ((failures++))

run_case "strict not downgradable by manual-only" 3 "$(make_checkpoint \
  standard strict subagent-allowed manual-only single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec "subagent:$INLINE")")" || ((failures++))

run_case "strict not downgradable by orchestrator-only" 3 "$(make_checkpoint \
  standard strict orchestrator-only manual-only single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec "self:$INLINE")")" || ((failures++))

# --- tier floor: High Risk ----------------------------------------------------

run_case "high risk test rejects subagent" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial High \
  single/test-design-and-implementation \
  "$(review_line single/test-design-and-implementation "subagent:$INLINE")")" || ((failures++))

run_case "high risk impl rejects subagent" 3 "$(make_checkpoint \
  standard adaptive subagent-allowed cross-agent-allowed single-module Simple High \
  single/feature-implementation \
  "$(review_line single/feature-implementation "subagent:$INLINE")")" || ((failures++))

run_case "high risk spec keeps complexity floor" 0 "$(make_checkpoint \
  standard adaptive subagent-allowed cross-agent-allowed single-module Trivial High \
  single/tech-spec "$(review_line single/tech-spec "self:$INLINE")")" || ((failures++))

# --- tier floor: Modeling Exemption Review ------------------------------------

run_case "exemption rejects self" 3 "$(as_exemption "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/modeling "$(review_line single/modeling "self:$INLINE")")")" || ((failures++))

run_case "exemption accepts subagent" 0 "$(as_exemption "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/modeling "$(review_line single/modeling "subagent:$INLINE")")")" || ((failures++))

run_case "modeling without exemption keeps complexity floor" 0 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/modeling "$(review_line single/modeling "self:$INLINE")")" || ((failures++))

# --- tier floor: Epic Plan Review (not downgradable) --------------------------

run_case "epic plan rejects subagent" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed epic Medium Normal \
  _workflow/plan "$(review_line _workflow/plan "subagent:$INLINE")")" || ((failures++))

run_case "epic plan not downgradable by manual-only" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed manual-only epic Medium Normal \
  _workflow/plan "$(review_line _workflow/plan "subagent:$INLINE")")" || ((failures++))

run_case "epic plan accepts cross-agent" 0 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed epic Medium Normal \
  _workflow/plan "$(review_line _workflow/plan "cross-agent:$JUDGMENT")")" || ((failures++))

# --- rule interaction: exemption floor is overridden by Strict (rule 2) -------

run_case "exemption under strict requires cross-agent" 3 "$(as_exemption "$(make_checkpoint \
  auto strict subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/modeling "$(review_line single/modeling "subagent:$INLINE")")")" || ((failures++))

run_case "exemption under strict accepts cross-agent" 0 "$(as_exemption "$(make_checkpoint \
  auto strict subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/modeling "$(review_line single/modeling "cross-agent:$JUDGMENT")")")" || ((failures++))

# --- rule 3 (High Risk) is downgradable by manual-only ------------------------

run_case "high risk downgrades to subagent under manual-only" 0 "$(make_checkpoint \
  auto adaptive subagent-allowed manual-only single-module Trivial High \
  single/feature-implementation \
  "$(review_line single/feature-implementation "subagent:$INLINE")")" || ((failures++))

# --- authorization ceilings ---------------------------------------------------

run_case "manual-only rejects cross-agent" 3 "$(make_checkpoint \
  standard adaptive subagent-allowed manual-only single-module Medium Normal \
  single/tech-spec "$(review_line single/tech-spec "cross-agent:$JUDGMENT")")" || ((failures++))

run_case "manual-only downgrades medium to subagent" 0 "$(make_checkpoint \
  standard adaptive subagent-allowed manual-only single-module Medium Normal \
  single/tech-spec "$(review_line single/tech-spec "subagent:$INLINE")")" || ((failures++))

run_case "orchestrator-only rejects subagent" 3 "$(make_checkpoint \
  standard adaptive orchestrator-only manual-only single-module Simple Normal \
  single/tech-spec "$(review_line single/tech-spec "subagent:$INLINE")")" || ((failures++))

run_case "orchestrator-only downgrades to self" 0 "$(make_checkpoint \
  standard adaptive orchestrator-only manual-only single-module Complex Normal \
  single/tech-spec "$(review_line single/tech-spec "self:$INLINE")")" || ((failures++))

# Platform-level "no subagent available" has no invisible path: it must be recorded
# as orchestrator-only. subagent-allowed + self stays a rejection.
run_case "subagent-allowed rejects unrecorded self downgrade" 3 "$(make_checkpoint \
  standard adaptive subagent-allowed cross-agent-allowed single-module Simple Normal \
  single/tech-spec "$(review_line single/tech-spec "self:$INLINE")")" || ((failures++))

run_case "subagent-allowed rejects unrecorded exemption self" 3 "$(as_exemption "$(make_checkpoint \
  standard adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/modeling "$(review_line single/modeling "self:$INLINE")")")" || ((failures++))

run_case "orchestrator-only downgrades exemption to self" 0 "$(as_exemption "$(make_checkpoint \
  standard adaptive orchestrator-only manual-only single-module Trivial Normal \
  single/modeling "$(review_line single/modeling "self:$INLINE")")")" || ((failures++))

# Content delegation and external review are independent permissions.
for stage in test-design-and-implementation feature-implementation; do
  for complexity in Trivial Simple Medium Complex; do
    for assurance in adaptive strict; do
      run_case "$assurance $complexity $stage: external review cannot become self" 3 "$(make_checkpoint \
        auto "$assurance" orchestrator-only cross-agent-allowed single-module "$complexity" High \
        "single/$stage" "$(review_line "single/$stage" "self:$INLINE")")" || ((failures++))
      run_case "$assurance $complexity $stage: controller can receive external review" 0 "$(make_checkpoint \
        auto "$assurance" orchestrator-only cross-agent-allowed single-module "$complexity" High \
        "single/$stage" "$(review_line "single/$stage" "cross-agent:$JUDGMENT")")" || ((failures++))
    done
  done
done

# --- format and pairing -------------------------------------------------------

run_case "rejects legacy executed value" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec "executed:$JUDGMENT")")" || ((failures++))

run_case "rejects legacy skipped value" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/tech-spec \
  "$(review_line single/tech-spec 'skipped:Trivial + Normal + reason')")" || ((failures++))

run_case "rejects unknown executor" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec "peer:$INLINE")")" || ((failures++))

run_case "rejects missing path" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec 'self:')")" || ((failures++))

run_case "clarification exempt" 0 "$(make_checkpoint \
  auto adaptive orchestrator-only manual-only single-module Simple Normal \
  single/clarification '')" || ((failures++))

run_case "missing review" 2 "$(make_checkpoint \
  standard adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/tech-spec '')" || ((failures++))

duplicate_content=$(make_checkpoint \
  standard adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/tech-spec \
  "$(review_line single/tech-spec "self:$INLINE")
$(review_line single/tech-spec "self:other.md#review")")
run_case "duplicate review" 3 "$duplicate_content" || ((failures++))

# --- checkpoint header validation ---------------------------------------------

missing_assurance=$(make_checkpoint \
  standard adaptive orchestrator-only manual-only single-module Trivial Normal \
  single/clarification '')
missing_assurance=${missing_assurance/$'**Assurance Profile**: adaptive\n'/}
run_case "missing assurance" 3 "$missing_assurance" || ((failures++))

run_case "invalid risk" 3 "$(make_checkpoint \
  standard adaptive orchestrator-only manual-only single-module Trivial Medium \
  single/clarification '')" || ((failures++))

missing_risk_evidence=$(make_checkpoint \
  standard adaptive orchestrator-only manual-only single-module Trivial Normal \
  single/clarification '')
missing_risk_evidence=${missing_risk_evidence/$'**Risk Evidence**: self-test evidence\n'/}
run_case "missing risk evidence" 3 "$missing_risk_evidence" || ((failures++))

# Scope must fail closed: an unknown value previously fell through to
# single-module, silently disabling the Epic Plan Review floor.
run_case "invalid scope fails closed" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed epicc Medium Normal \
  _workflow/plan "$(review_line _workflow/plan "subagent:$INLINE")")" || ((failures++))

missing_scope=$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/clarification '')
missing_scope=${missing_scope/$'**Scope**: single-module\n'/}
run_case "missing scope" 3 "$missing_scope" || ((failures++))

# --- Review Result evidence must actually exist -------------------------------
# A well-formed path that points at nothing used to pass: the regex matched and
# the file was never opened, so a stage could carry review evidence that looked
# compliant and was not.

run_case "nonexistent review path rejected" 2 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/tech-spec "$(review_line single/tech-spec "cross-agent:$MISSING")")" || ((failures++))

run_case "empty review file rejected" 2 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/tech-spec "$(review_line single/tech-spec "cross-agent:$EMPTY")")" || ((failures++))

run_case "anchor fragment stripped before stat" 0 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Simple Normal \
  single/tech-spec "$(review_line single/tech-spec "subagent:$INLINE")")" || ((failures++))

run_case "multi-path accepts when both exist" 0 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/test-design "$(review_line single/test-design "cross-agent:$JUDGMENT,$JUDGMENT")")" || ((failures++))

run_case "multi-path rejects when one is missing" 2 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/test-design "$(review_line single/test-design "cross-agent:$JUDGMENT,$MISSING")")" || ((failures++))

# Degenerate path segments must be rejected, not skipped. Skipping them was a
# fail-open: an anchor with no path passed the whole entry.
run_case "anchor without path rejected" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec 'self:#审查记录')")" || ((failures++))

run_case "trailing empty segment rejected" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/test-design "$(review_line single/test-design "cross-agent:$JUDGMENT,")")" || ((failures++))

run_case "leading empty segment rejected" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/test-design "$(review_line single/test-design "cross-agent:,$JUDGMENT")")" || ((failures++))

run_case "doubled comma rejected" 3 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/test-design "$(review_line single/test-design "cross-agent:$JUDGMENT,,$JUDGMENT")")" || ((failures++))

mkdir -p .agent-loop/a-directory
run_case "directory rejected as review record" 2 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec 'self:.agent-loop/a-directory')")" || ((failures++))

# --- --repo-root ---------------------------------------------------------------

run_case_repo_root() {
  local name="$1" expected="$2" root="$3" content="$4" actual
  printf '%s\n' "$content" > checkpoint.md
  set +e
  "$CHECK_SCRIPT" --checkpoint checkpoint.md --repo-root "$root" >/dev/null 2>&1
  actual=$?
  set -e
  if [[ "$actual" == "$expected" ]]; then
    echo "PASS [$name] exit=$actual"
  else
    echo "FAIL [$name] expected=$expected actual=$actual"
    return 1
  fi
}

repo_root_case=$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/tech-spec "$(review_line single/tech-spec "cross-agent:$JUDGMENT")")

run_case_repo_root "explicit repo-root resolves relative path" 0 "$TEST_DIR" "$repo_root_case" || ((failures++))
run_case_repo_root "wrong repo-root rejects relative path" 2 "$TEST_DIR/docs" "$repo_root_case" || ((failures++))

run_case "absolute review path accepted" 0 "$(make_checkpoint \
  auto adaptive subagent-allowed cross-agent-allowed single-module Medium Normal \
  single/tech-spec "$(review_line single/tech-spec "cross-agent:$TEST_DIR/$JUDGMENT")")" || ((failures++))

run_case "invalid worker policy" 3 "$(make_checkpoint \
  auto adaptive bogus-policy cross-agent-allowed single-module Trivial Normal \
  single/tech-spec "$(review_line single/tech-spec "self:$INLINE")")" || ((failures++))

exit "$failures"
