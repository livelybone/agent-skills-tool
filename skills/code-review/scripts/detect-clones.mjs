import { execFileSync } from 'node:child_process';
import {
  lstatSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, renameSync, rmSync, writeFileSync,
} from 'node:fs';
import { isAbsolute, join, relative, resolve, sep } from 'node:path';
import { parseArgs } from 'node:util';

const IGNORE = [
  '**/node_modules/**', '**/.git/**', '**/dist/**', '**/build/**', '**/.code-review/**', '**/.agent-loop/**',
  '**/coverage/**', '**/*.min.*', '**/vendor/**', '**/*.lock', '**/package-lock.json', '**/pnpm-lock.yaml',
].join(',');

function parseOptions() {
  const { values } = parseArgs({
    options: {
      scope: { type: 'string', default: 'full' }, base: { type: 'string', default: 'main' },
      'min-lines': { type: 'string', default: '5' }, 'min-tokens': { type: 'string', default: '50' },
      path: { type: 'string' }, help: { type: 'boolean', short: 'h' },
    },
  });
  if (values.help) {
    console.log('detect-clones.sh [--scope=full|diff] [--base=main] [--min-lines=5] [--min-tokens=50] [--path=dir]');
    console.log('diff selects branch + staged + unstaged + untracked paths. Scans current on-disk content only.');
    process.exit(0);
  }
  if (!['full', 'diff'].includes(values.scope) || !values.base || values.path === '') {
    throw new Error('Expected scope full or diff, a nonempty base and a directory');
  }
  for (const key of ['min-lines', 'min-tokens']) {
    if (!/^[1-9]\d*$/.test(values[key])) throw new Error(key + ' must be a positive integer');
  }
  return values;
}

function git(cwd, ...args) {
  return execFileSync('git', ['--literal-pathspecs', ...args], {
    cwd, encoding: 'utf8', maxBuffer: 32 * 1024 * 1024, env: { ...process.env, GIT_OPTIONAL_LOCKS: '0' },
  });
}

function inside(root, file) {
  const name = relative(root, file);
  return name !== '..' && !name.startsWith('..' + sep) && !isAbsolute(name);
}

// Keep the index and working tree separate. Two changes to one path can cancel out in a single diff.
function changedFiles(root, target, base) {
  const names = new Set();
  const add = (...args) => {
    const raw = git(root, ...args, '-z', '--', relative(root, target) || '.');
    for (const name of raw.split('\0')) {
      if (name && !name.startsWith('.code-review/')) names.add(name);
    }
  };
  const diff = ['diff', '--no-ext-diff', '--no-renames', '--name-only'];
  if (base !== 'HEAD') {
    const commit = git(root, 'rev-parse', '--verify', '--end-of-options', base + '^{commit}').trim();
    const start = git(root, 'merge-base', commit, 'HEAD').trim();
    add(...diff, start, 'HEAD');
  }
  add(...diff, '--cached');
  add(...diff);
  add('ls-files', '--others', '--exclude-standard');
  return [...names].sort();
}

function findScanner(cwd) {
  const options = { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] };
  let command = ['jscpd'];
  let version;
  try {
    version = execFileSync(command[0], ['--version'], options);
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    command = ['npx', '--offline', '--no-install', 'jscpd'];
    version = execFileSync(command[0], [...command.slice(1), '--version'], options);
  }
  const major = Number(version.match(/\b(\d+)\.\d+\.\d+/)?.[1]);
  if (![4, 5].includes(major)) throw new Error('Expected local jscpd 4.x or 5.x');
  return [...command, ...(major === 4 ? ['--noSymlinks', '--gitignore'] : [])];
}

function scan(target, temp, options) {
  const [program, ...prefix] = findScanner(temp);
  // Isolate output and ignore project overrides that could change the reporter or reuse an old result.
  const config = join(temp, 'config.json');
  writeFileSync(config, '{}');
  execFileSync(program, [
    ...prefix, '--config', config, '--absolute', '--min-lines', options['min-lines'],
    '--min-tokens', options['min-tokens'], '--threshold', '100', '--reporters', 'json',
    '--output', temp, '--ignore', IGNORE, target,
  ], { cwd: temp, stdio: ['ignore', 'ignore', 'inherit'] });
  const raw = join(temp, 'jscpd-report.json');
  if (!lstatSync(raw, { throwIfNoEntry: false })?.isFile()) throw new Error('No fresh jscpd report');
  const report = JSON.parse(readFileSync(raw, 'utf8'));
  const total = report?.statistics?.total;
  if (!Array.isArray(report?.duplicates) || !Number.isInteger(total?.sources) || total.sources < 0 ||
      total.clones !== report.duplicates.length) throw new Error('Invalid jscpd report');
  if (!total.sources) throw new Error('No sources scanned. Check formats, ignores and thresholds');
  return report;
}

function selectClones(report, root, target, files) {
  const changed = new Set(files);
  report._totalBeforeFilter = report.duplicates.length;
  report.duplicates = report.duplicates.filter(pair => {
    const paths = [pair.firstFile, pair.secondFile].map(file => {
      if (!file?.name || !isAbsolute(file.name) || !inside(target, file.name)) {
        throw new Error('Missing or out-of-scope jscpd path');
      }
      return relative(root, file.name);
    });
    // The reviewer can read the source at the reported location. Avoid copying fragments into artifacts.
    delete pair.fragment;
    return !files || paths.some(name => changed.has(name));
  });
  return report;
}

function createReport(root, target, temp, options) {
  const files = options.scope === 'diff' ? changedFiles(root, target, options.base) : undefined;
  if (files && !files.some(file => lstatSync(join(root, file), { throwIfNoEntry: false })?.isFile())) {
    const total = { sources: 0, clones: 0, duplicatedLines: 0, percentage: 0 };
    return {
      _scope: options.scope, _changedFiles: files, _totalBeforeFilter: 0, duplicates: [], statistics: { total },
      _status: files.length ? 'no-current-files' : 'no-changes',
    };
  }
  const report = selectClones(scan(target, temp, options), root, target, files);
  return { ...report, _scope: options.scope, _changedFiles: files, _status: 'scanned' };
}

function main() {
  const options = parseOptions();
  const root = realpathSync(git(process.cwd(), 'rev-parse', '--show-toplevel').replace(/\n$/, ''));
  const target = realpathSync(resolve(options.path ?? root));
  if (!inside(root, target) || !lstatSync(target).isDirectory()) throw new Error('Expected a directory in this repo');
  const output = join(root, '.code-review');
  mkdirSync(output, { recursive: true, mode: 0o700 });
  if (!lstatSync(output).isDirectory()) throw new Error('Unsafe report directory');
  const destination = join(output, 'clones-report.json');
  const temp = mkdtempSync(join(output, '.scan-'));
  try {
    const report = createReport(root, target, temp, options);
    const pending = join(temp, 'result.json');
    writeFileSync(pending, JSON.stringify(report, null, 2) + '\n', { mode: 0o600 });
    renameSync(pending, destination);
    const sources = report.statistics.total.sources;
    console.log(report._status, 'sources:', sources, 'matching pairs:', report.duplicates.length);
    console.log('Report:', destination);
  } finally {
    rmSync(temp, { recursive: true, force: true });
  }
}

try {
  main();
} catch (error) {
  console.error('Scan failed. No new report. Ignore any previous result.', error.message);
  process.exitCode = 1;
}
