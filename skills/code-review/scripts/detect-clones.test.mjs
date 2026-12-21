import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, readdirSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const SCRIPT = fileURLToPath(new URL('./detect-clones.sh', import.meta.url));

// Tests exercise Git and the actual CLI. A local stand-in fixes scanner output across machines.
const SCANNER = String.raw`#!/usr/bin/env node
const { join } = require('node:path');
const { writeFileSync } = require('node:fs');
const args = process.argv;
if (args.includes('--version')) {
  console.log('jscpd 5.4.3');
  process.exit(0);
}
const target = args.at(-1);
const file = join(args[args.indexOf('--output') + 1], 'jscpd-report.json');
const mode = process.env.FIXTURE_MODE;
if (mode === 'missing') process.exit(0);
if (mode === 'error') process.exit(7);
const entry = name => ({ name: join(target, name) });
const duplicates = JSON.parse(process.env.PAIRS).map(([a, b]) => ({
  firstFile: entry(a), secondFile: entry(b), fragment: 'not for publication',
}));
const total = { sources: mode === 'empty' ? 0 : 8, clones: duplicates.length };
const report = { duplicates, statistics: { total } };
writeFileSync(file, mode === 'broken' ? '{}' : JSON.stringify(report));
`;

function fixture(t) {
  const base = realpathSync(mkdtempSync(join(tmpdir(), "code review's ")));
  t.after(() => rmSync(base, { recursive: true, force: true }));
  const root = join(base, 'store');
  const output = join(root, '.code-review');
  const write = (file, data) => writeFileSync(join(root, file), data);
  const git = (...args) => execFileSync('git', [
    '-c', 'user.name=fixture', '-c', 'user.email=fixture@example.org', '-c', 'commit.gpgsign=false',
    '-c', 'core.hooksPath=/dev/null', ...args,
  ], { cwd: root });
  writeFileSync(join(base, 'jscpd'), SCANNER, { mode: 0o700 });
  execFileSync('git', ['init', '-q', '-b', 'main', root]);
  for (const file of ['x.js', 'xx.js', 'nested.js', 'base.js']) write(file, 'initial');
  write('.gitignore', 'ignored.js\n');
  git('add', '.');
  git('commit', '-qm', 'initial');
  const run = (args = [], pairs = [], mode = '') => spawnSync('bash', [SCRIPT, '--scope=diff', ...args], {
    cwd: root, encoding: 'utf8',
    env: { ...process.env, PATH: base + ':' + process.env.PATH, PAIRS: JSON.stringify(pairs), FIXTURE_MODE: mode },
  });
  const report = () => JSON.parse(readFileSync(join(output, 'clones-report.json'), 'utf8'));
  return { git, root, output, write, run, report };
}

test('includes committed, index, worktree and untracked names without substring matches', t => {
  const { git, write, run, report } = fixture(t);
  git('switch', '-qc', 'feature');
  write('base.js', 'committed');
  git('commit', '-qam', 'feature');
  write('x.js', 'staged');
  git('add', 'x.js');
  write('x.js', 'initial'); // would disappear in a simple diff against HEAD
  write('nested.js', 'not staged');
  const special = "user's 价\n格.js";
  write(special, 'new');
  write('ignored.js', 'outside');
  const result = run([], [['xx.js', 'xx.js'], ['xx.js', special], ['x.js', 'xx.js']]);
  assert.equal(result.status, 0, result.stderr);
  const data = report();
  assert.deepEqual(data._changedFiles, ['base.js', 'nested.js', special, 'x.js'].sort());
  assert.equal(data._totalBeforeFilter, 3);
  assert.equal(data.duplicates.length, 2);
  assert.ok(!('fragment' in data.duplicates[0]));
});

test('HEAD only, literal subdirectory, rename and deleted path', t => {
  const { git, root, write, run, report } = fixture(t);
  git('switch', '-qc', 'feature');
  git('rm', '-q', 'base.js');
  git('commit', '-qm', 'remove');
  execFileSync('mkdir', [join(root, '[src]')]);
  git('mv', 'x.js', '[src]/moved.js');
  write('nested.js', 'unstaged');
  const result = run(['--path=[src]', '--base=HEAD'], [['moved.js', 'moved.js']]);
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(report()._changedFiles, ['[src]/moved.js']);
  assert.equal(report().duplicates.length, 1);
  assert.equal(run(['--base=HEAD']).status, 0);
  assert.deepEqual(report()._changedFiles, ['[src]/moved.js', 'nested.js', 'x.js']);
});

test('distinct results for clean, removed-only, and a full scan', t => {
  const { git, run, report } = fixture(t);
  assert.equal(run([], [], 'error').status, 0);
  assert.equal(report()._status, 'no-changes');
  git('rm', '-q', 'x.js');
  assert.equal(run([], [], 'error').status, 0);
  assert.equal(report()._status, 'no-current-files');
  assert.equal(run(['--scope=full'], [['xx.js', 'base.js']]).status, 0);
  assert.equal(report()._status, 'scanned');
  assert.equal(report().duplicates.length, 1);
});

test('failed scans never reuse old raw output, replace a good report, or leave partial data', t => {
  const { write, run, report, output } = fixture(t);
  write('x.js', 'new');
  assert.equal(run([], [['xx.js', 'x.js']]).status, 0);
  const original = report();
  write('.code-review/jscpd-report.json', JSON.stringify(original));
  for (const mode of ['empty', 'missing', 'broken', 'error']) {
    assert.equal(run([], [], mode).status, 1);
    assert.deepEqual(report(), original);
  }
  assert.deepEqual(readdirSync(output).sort(), ['clones-report.json', 'jscpd-report.json']);
});

test('reject invalid options, missing base, escaping paths and symlinked report directories', t => {
  const { run, root, output } = fixture(t);
  for (const option of ['--scope=partial', '--min-lines=0', '--base=absent', '--path=..']) {
    assert.equal(run([option]).status, 1);
  }
  rmSync(output, { recursive: true, force: true });
  symlinkSync(root, output);
  assert.equal(run().status, 1);
});
