import { readFileSync, realpathSync, statSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const MAX_AUTOMATIC_REWORK = 2;
const TARGET_STAGE = new Map([
  ['model', 'modeling'], ['plan', 'plan'], ['spec', 'tech-spec'],
  ['test', 'test-design-and-implementation'], ['implementation', 'feature-implementation'],
]);

function isText(value) {
  return typeof value === 'string' && value.trim() !== '' &&
    !/^(?:<.*>|-|none|null|tbd|unknown|n\/a|todo)$/i.test(value.trim());
}

function readField(checkpoint, name) {
  const prefix = '**' + name + '**:';
  const lines = checkpoint.split(/\r?\n/).filter(line => line.startsWith(prefix));
  const value = lines[0]?.slice(prefix.length).trim();
  if (lines.length !== 1 || !isText(value)) throw new Error('Missing or duplicate checkpoint field: ' + name);
  return value;
}

function hasReason(entry) {
  return isText(entry?.issue) && isText(entry?.basis);
}

function readPolicy(checkpoint) {
  const mode = readField(checkpoint, 'Run Mode');
  const scope = readField(checkpoint, 'Scope');
  const baseline = readField(checkpoint, 'Requirement Baseline ID');
  const signals = JSON.parse(readField(checkpoint, 'Acceptance Signals'));
  const history = JSON.parse(readField(checkpoint, 'Rework History'));
  if (!['standard', 'auto'].includes(mode) || !['single-module', 'epic'].includes(scope)) {
    throw new Error('Invalid workflow mode or scope');
  }
  if (!Array.isArray(signals) || !signals.length || !signals.every(isText) ||
      new Set(signals).size !== signals.length) {
    throw new Error('Expected nonempty, unique acceptance signal IDs');
  }
  if (!Array.isArray(history) || !history.every(hasReason) || history.length > MAX_AUTOMATIC_REWORK) {
    throw new Error('Invalid rework history');
  }
  return { baseline, mode, scope, signals, history };
}

// The report can only cite a separately supplied record. A current negative
// observation cannot disappear when the report cites a different entry.
function validReading(value) {
  return isText(value) && !/^(pass|fail|ok|通过|失败|不通过|未执行|未验证|未运行|未测试|skipped|not (run|tested|executed))$/i.test(value.trim());
}

function observationsForTarget(records, baseline, target) {
  const valid = new Map();
  const failures = new Set();
  for (const [id, observation] of Object.entries(records ?? {})) {
    if (!validReading(id) || observation?.baseline !== baseline || observation.target !== target ||
        !validReading(observation.source) || !validReading(observation.observed) ||
        !['review', 'replay', 'record', 'recompute'].includes(observation.method) ||
        (observation.signal === null) !== (observation.method === 'review')) continue;
    valid.set(id, observation);
    if (observation.status === 'FAIL') failures.add(observation.signal);
  }
  return (claim, signal) => {
    if (failures.has(signal)) return 'FAIL';
    if (!claim || claim.target !== target || !validReading(claim.evidence)) return 'UNKNOWN';
    if (!['PASS', 'FAIL', 'UNKNOWN'].includes(claim.status)) throw new Error('Invalid observation status');
    const observation = valid.get(claim.evidence);
    if (observation?.signal !== signal || observation.status !== 'PASS') return 'UNKNOWN';
    return claim.status === 'PASS' ? 'PASS' : 'UNKNOWN';
  };
}

function routeFailure(policy, cause) {
  const stage = TARGET_STAGE.get(cause?.kind);
  if (cause?.kind === 'requirement') return { action: 'clarify', stage: 'clarification' };
  if (!stage || !hasReason(cause) || (stage === 'plan' && policy.scope !== 'epic')) {
    return { action: 'blocked', reason: 'unresolved-cause' };
  }
  if (policy.mode === 'standard') return { action: 'confirm', stage };
  if (policy.history.length >= MAX_AUTOMATIC_REWORK) return { action: 'blocked', reason: 'rework-limit', stage };
  const issue = cause.issue.trim();
  const basis = cause.basis.trim();
  if (policy.history.some(old => old.issue.trim() === issue && old.basis.trim() === basis)) {
    return { action: 'blocked', reason: 'no-progress', stage };
  }
  return { action: 'rework', stage, nextHistory: [...policy.history, { issue, basis }] };
}

/** Evaluate recorded evidence only. This command never authorizes a worker or changes the checkpoint. */
export function decideDelivery(checkpoint, report, target, observations) {
  const policy = readPolicy(checkpoint);
  if (!isText(target)) throw new Error('A current delivery target is required');
  if (report?.baseline !== policy.baseline) return { status: 'UNKNOWN', action: 'collect', reason: 'stale-baseline' };
  const validation = report.validation ?? {};
  if (typeof validation !== 'object' || Array.isArray(validation)) throw new Error('Expected validation by signal ID');
  if (observations != null && (typeof observations !== 'object' || Array.isArray(observations))) {
    throw new Error('Expected a separate observation index by evidence ID');
  }
  const evaluate = observationsForTarget(observations, policy.baseline, target);
  const review = evaluate(report.review, null);
  const results = policy.signals.map(id => [id, evaluate(Object.hasOwn(validation, id) ? validation[id] : null, id)]);
  const unexpected = Object.keys(validation).filter(id => !policy.signals.includes(id));
  const checks = { review, validation: Object.fromEntries(results), unexpected };
  const statuses = [review, ...results.map(([, status]) => status)];
  if (statuses.includes('FAIL')) return { ...checks, status: 'FAIL', ...routeFailure(policy, report.cause) };
  if (unexpected.length || statuses.includes('UNKNOWN') || report.cause != null) {
    return { ...checks, status: 'UNKNOWN', action: 'collect', reason: 'incomplete-or-inconsistent-evidence' };
  }
  return { ...checks, status: 'PASS', action: 'pass' };
}

function main(args) {
  if (args.length < 3 || args.length > 4) {
    throw new Error('Usage: node check-delivery.mjs <checkpoint> <report> <current-target> [observation-index]');
  }
  const [checkpoint, report, target, index] = args;
  if (index) {
    const a = statSync(index, { bigint: true });
    const b = statSync(report, { bigint: true });
    if (a.dev === b.dev && a.ino === b.ino) throw new Error('Report cannot certify itself');
  }
  const records = index ? JSON.parse(readFileSync(index, 'utf8')) : undefined;
  const result = decideDelivery(readFileSync(checkpoint, 'utf8'), JSON.parse(readFileSync(report, 'utf8')), target, records);
  console.log(JSON.stringify(result));
  if (result.status !== 'PASS') process.exitCode = result.action === 'rework' ? 2 : 3;
}

if (process.argv[1] && process.argv[1] !== '-' && import.meta.url === pathToFileURL(realpathSync(process.argv[1])).href) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error('Delivery check blocked:', error.message);
    process.exitCode = 1;
  }
}
