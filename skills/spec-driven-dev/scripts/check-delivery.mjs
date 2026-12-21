import { readFileSync, realpathSync } from 'node:fs';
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

// A result from a different build, environment or working tree cannot decide this target, even if it failed.
function assess(observation, target) {
  if (!observation || observation.target !== target || !isText(observation.evidence)) return 'UNKNOWN';
  if (/^(pass|fail|ok|通过|失败|不通过)$/i.test(observation.evidence.trim())) return 'UNKNOWN';
  if (!['PASS', 'FAIL', 'UNKNOWN'].includes(observation.status)) throw new Error('Invalid observation status');
  return observation.status;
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
export function decideDelivery(checkpoint, report, target) {
  const policy = readPolicy(checkpoint);
  if (!isText(target)) throw new Error('A current delivery target is required');
  if (report?.baseline !== policy.baseline) return { status: 'UNKNOWN', action: 'collect', reason: 'stale-baseline' };
  const validation = report.validation ?? {};
  if (typeof validation !== 'object' || Array.isArray(validation)) throw new Error('Expected validation by signal ID');
  const review = assess(report.review, target);
  const results = policy.signals.map(id => [id, assess(Object.hasOwn(validation, id) ? validation[id] : null, target)]);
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
  if (args.length !== 3) throw new Error('Usage: node check-delivery.mjs <checkpoint> <report> <current-target>');
  const [checkpoint, report, target] = args;
  const result = decideDelivery(readFileSync(checkpoint, 'utf8'), JSON.parse(readFileSync(report, 'utf8')), target);
  console.log(JSON.stringify(result));
  if (result.status !== 'PASS') process.exitCode = result.action === 'rework' ? 2 : 3;
}

if (process.argv[1] && import.meta.url === pathToFileURL(realpathSync(process.argv[1])).href) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error('Delivery check blocked:', error.message);
    process.exitCode = 1;
  }
}
