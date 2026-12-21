import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { decideDelivery } from './check-delivery.mjs';

const TARGET = 'R7@preview';
const CAUSE = { kind: 'implementation', issue: 'closed/reset', basis: 'unconditional state reset on switch' };

function checkpoint({ mode = 'auto', scope = 'single-module', history = [], signals = ['open', 'closed'] } = {}) {
  return [
    '**Run Mode**: ' + mode, '**Scope**: ' + scope, '**Requirement Baseline ID**: req-7@r1',
    '**Acceptance Signals**: ' + JSON.stringify(signals), '**Rework History**: ' + JSON.stringify(history),
  ].join('\n');
}

function passing() {
  return {
    baseline: 'req-7@r1',
    review: { status: 'PASS', target: TARGET, evidence: 'review-17.md L22-39' },
    validation: {
      open: { status: 'PASS', target: TARGET, evidence: 'trace 34: open to open' },
      closed: { status: 'PASS', target: TARGET, evidence: 'trace 35: closed to closed' },
    },
  };
}

function failing(kind = 'implementation') {
  const report = passing();
  report.validation.closed = { status: 'FAIL', target: TARGET, evidence: 'trace 36: closed to open' };
  report.cause = { ...CAUSE, kind };
  return report;
}

test('each mandatory signal and a separate review are required', () => {
  assert.equal(decideDelivery(checkpoint(), passing(), TARGET).action, 'pass');
  for (const key of ['review', 'validation']) {
    const report = passing();
    delete report[key];
    assert.equal(decideDelivery(checkpoint(), report, TARGET).status, 'UNKNOWN');
  }
  const report = passing();
  delete report.validation.closed;
  assert.equal(decideDelivery(checkpoint(), report, TARGET).validation.closed, 'UNKNOWN');
  report.validation.wrong = passing().validation.open;
  assert.equal(decideDelivery(checkpoint(), report, TARGET).action, 'collect');
});

test('missing evidence, placeholders, stale evidence and wrong target do not prove an outcome', () => {
  for (const evidence of ['', null, '  ', 'PASS', 'TBD', '<missing>']) {
    const report = passing();
    report.validation.open.evidence = evidence;
    assert.equal(decideDelivery(checkpoint(), report, TARGET).action, 'collect');
  }
  const report = failing();
  report.validation.closed.target = 'R6@preview';
  assert.equal(decideDelivery(checkpoint(), report, TARGET).status, 'UNKNOWN');
  assert.equal(decideDelivery(checkpoint(), passing(), 'R7@production').status, 'UNKNOWN');
  report.baseline = 'old';
  assert.equal(decideDelivery(checkpoint(), report, TARGET).reason, 'stale-baseline');
});

test('confirmed review failure keeps other gaps visible and routes broken tests to stage 8', () => {
  const report = passing();
  report.review = { status: 'FAIL', target: TARGET, evidence: 'case.test.js:12 asserts true' };
  report.cause = { kind: 'test', issue: 'unconstrained assertion', basis: 'constant true, line 12' };
  delete report.validation;
  const result = decideDelivery(checkpoint(), report, TARGET);
  assert.equal(result.status, 'FAIL');
  assert.equal(result.stage, 'test-design-and-implementation');
  assert.equal(result.validation.open, 'UNKNOWN');
  assert.equal(result.action, 'rework');
});

test('choose the cause, not the gate that observed it', () => {
  const stages = [['model', 'modeling'], ['spec', 'tech-spec'], ['implementation', 'feature-implementation']];
  for (const [kind, stage] of stages) {
    assert.equal(decideDelivery(checkpoint(), failing(kind), TARGET).stage, stage);
  }
  const epic = checkpoint({ scope: 'epic' });
  assert.equal(decideDelivery(epic, failing('plan'), TARGET).stage, 'plan');
  assert.equal(decideDelivery(checkpoint(), failing('plan'), TARGET).action, 'blocked');
  assert.equal(decideDelivery(checkpoint(), failing('requirement'), TARGET).action, 'clarify');
  assert.equal(decideDelivery(checkpoint(), failing('unproven'), TARGET).action, 'blocked');
});

test('no silent retry for Standard, missing cause, or new evidence without a diagnosis', () => {
  const standard = checkpoint({ mode: 'standard' });
  assert.equal(decideDelivery(standard, failing(), TARGET).action, 'confirm');
  const report = failing();
  delete report.cause.basis;
  assert.equal(decideDelivery(checkpoint(), report, TARGET).action, 'blocked');
  delete report.cause;
  assert.equal(decideDelivery(checkpoint(), report, TARGET).status, 'FAIL');
  const stale = passing();
  stale.cause = CAUSE;
  assert.equal(decideDelivery(checkpoint(), stale, TARGET).status, 'UNKNOWN');
});

test('resume a checkpoint, stop on repeated cause, cap across stages, allow pass after last repair', () => {
  const first = decideDelivery(checkpoint(), failing(), TARGET);
  assert.equal(first.nextHistory.length, 1);
  const resumed = checkpoint({ history: first.nextHistory });
  const repeated = failing('spec');
  repeated.cause.basis += ' ';
  assert.equal(decideDelivery(resumed, repeated, TARGET).reason, 'no-progress');
  const later = failing('spec');
  later.cause.basis = 'unhandled transition at spec rule C7';
  const second = decideDelivery(resumed, later, TARGET);
  assert.equal(second.nextHistory.length, 2);
  const exhausted = checkpoint({ history: second.nextHistory });
  const third = failing();
  third.cause.issue = 'a distinct problem';
  assert.equal(decideDelivery(exhausted, third, TARGET).reason, 'rework-limit');
  assert.equal(decideDelivery(exhausted, passing(), TARGET).status, 'PASS');
  assert.equal(decideDelivery(exhausted, passing(), 'R8@preview').action, 'collect');
});

test('bad checkpoints and malformed verdicts cannot silently pass', () => {
  const bad = [
    checkpoint({ signals: [] }), checkpoint({ signals: ['A', 'A'] }), checkpoint({ history: [{}] }),
    checkpoint({ mode: 'automatic' }), checkpoint({ scope: 'other' }), checkpoint().split('\n').slice(0, -1).join('\n'),
    checkpoint() + '\n**Run Mode**: standard',
  ];
  for (const text of bad) assert.throws(() => decideDelivery(text, passing(), TARGET));
  const report = passing();
  report.review.status = 'green';
  assert.throws(() => decideDelivery(checkpoint(), report, TARGET));
});

test('documented example through a symlinked CLI: rework, stale target, pass, broken input', t => {
  const dir = mkdtempSync(join(tmpdir(), 'delivery '));
  t.after(() => rmSync(dir, { force: true, recursive: true }));
  const script = join(dir, 'check.mjs');
  symlinkSync(fileURLToPath(new URL('./check-delivery.mjs', import.meta.url)), script);
  const guide = readFileSync(new URL('../guides/delivery.md', import.meta.url), 'utf8');
  const field = guide.match(/\x60{3}text\n([^]*?)\x60{3}/)[1];
  const example = guide.match(/\x60{3}json\n([^]*?)\x60{3}/)[1];
  const state = join(dir, 'checkpoint.md');
  const report = join(dir, 'delivery.json');
  writeFileSync(state, field);
  writeFileSync(report, example);
  const run = target => spawnSync(process.execPath, [script, state, report, target], { encoding: 'utf8' });
  const result = run(TARGET);
  assert.equal(result.status, 2, result.stderr);
  assert.equal(JSON.parse(result.stdout).stage, 'feature-implementation');
  assert.equal(run('R6@preview').status, 3);
  writeFileSync(report, JSON.stringify(passing()));
  assert.equal(run(TARGET).status, 0);
  writeFileSync(report, '{');
  assert.equal(run(TARGET).status, 1);
  assert.equal(readFileSync(state, 'utf8'), field);
});
