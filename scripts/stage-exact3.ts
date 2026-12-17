import { copyFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { basename, dirname, join, resolve } from 'node:path';

const app = resolve(import.meta.dir, '../apps/multiplexer');

// stage only versioned inputs. never copy a signing profile, local keys or native build products.
export function stageSources(destination: string) {
  const files = Bun.spawnSync(['git', 'ls-files', '-z', '--', '*.contract', '*.ts', 'app.json',
    'app.tamber', 'assets', 'strings', 'modules/apple', 'PrivacyInfo.xcprivacy'], { cwd: app });
  if (files.exitCode !== 0) throw new Error(files.stderr.toString() || 'could not list the tracked app sources');
  const paths = files.stdout.toString().split('\0').filter(Boolean);
  if (!paths.includes('app.contract')) throw new Error('missing tracked app.contract');
  mkdirSync(destination);
  for (const file of paths) {
    const out = join(destination, file);
    mkdirSync(dirname(out), { recursive: true });
    copyFileSync(join(app, file), out);
  }
  const manifest = join(destination, 'app.json');
  const config = JSON.parse(readFileSync(manifest, 'utf8'));
  config.packages = [...new Set([...(config.packages ?? []), '@exact/clipboard', '@exact/notifications'])];
  config.grants = [...new Set([...(config.grants ?? []), 'clipboard.write'])];
  writeFileSync(manifest, JSON.stringify(config, null, 2) + '\n');
  const theme = readFileSync(join(destination, 'app.tamber'), 'utf8');
  writeFileSync(join(destination, 'app.forma'), theme.replace(/^tamber /, 'forma '));
  return paths.filter(file => file.endsWith('.contract'));
}

// group compiler diagnostics without repeating the planner's first error or printing source excerpts.
export function migrationSummary(report: string) {
  const unreadable = 'Could not summarize the Contract diagnostics. See the saved report.';
  let items: unknown;
  try { items = JSON.parse(report); } catch { return unreadable; }
  if (!Array.isArray(items)) return unreadable;
  const imports: string[] = [], exports: string[] = [], other: string[] = [];
  for (const item of items) {
    if (typeof item?.id !== 'string' || typeof item.message !== 'string') return unreadable;
    const where = typeof item.file === 'string' ? '  ' + [basename(item.file), item.line, item.col].filter(Boolean).join(':') : '';
    if (item.id === 'contract-use-standard-unavailable') {
      const name = /standard module `(@exact\/[\w/-]+)`/.exec(item.message)?.[1];
      if (name) { imports.push(name + where); continue; }
    }
    if (item.id === 'contract-use-unknown') {
      const missing = /^`(@exact\/[\w/-]+)`[^`]+`(\w+)`/.exec(item.message);
      if (missing) { exports.push(missing[1] + '.' + missing[2] + where); continue; }
    }
    other.push(item.id + where);
  }
  const groups = { 'Unavailable imports': imports, 'Missing exports': exports, 'Other diagnostics': other };
  return Object.entries(groups).flatMap(([title, rows]) =>
    rows.length ? [title + ' (' + rows.length + ')', ...rows.map(row => '  ' + row)] : []).join('\n');
}

function main(args: string[]) {
  if (args.length !== 2) throw new Error('usage: bun scripts/stage-exact3.ts <exact3-checkout> <new-directory>');
  const bin = resolve(args[0], 'target/debug');
  const cwd = resolve(args[1]);
  if (existsSync(cwd)) throw new Error('destination exists, choose a new directory');
  for (const name of ['contract', 'exact']) {
    if (!existsSync(join(bin, name))) throw new Error(`build the Exact 3 ${name} binary first`);
  }
  migrateSources(cwd, bin);
  // a host plan can succeed before the compiler runs. also check the full source on both targets.
  for (const target of ['ios', 'macos']) {
    const checks = [
      ['contract', 'build', 'app.contract', '--target', target, '--json', '--errors-only'],
      ['exact', 'check', target, '--json'],
      ['exact', 'build', target, '--plan', ...(target === 'ios' ? ['--sdk', 'simulator'] : []), '--json'],
    ];
    for (const [name, ...args] of checks) {
      const result = Bun.spawnSync([join(bin, name), ...args], { cwd, stderr: 'inherit' });
      const report = join(cwd, `${name}-${target}${args[0] === 'check' ? '-check' : ''}.json`);
      writeFileSync(report, result.stdout);
      console.log(`${name} ${args[0]} exited with ${result.exitCode}. Report saved in ${report}`);
      if (result.exitCode !== 0) process.exitCode = 1;
      if (name === 'contract') {
        const summary = migrationSummary(result.stdout.toString());
        if (summary) {
          console.log(summary);
          process.exitCode = 1;
        }
      }
    }
  }
}

export function migrateSources(cwd: string, bin: string) {
  const files = stageSources(cwd);
  console.log(`Staging ${files.length} contracts in ${cwd}`);
  for (const file of files) {
    const step = Bun.spawnSync([join(bin, 'contract'), 'migrate', file], { cwd });
    if (step.exitCode !== 0) throw new Error(`${file}: ${step.stderr}${step.stdout}`);
  }
}

if (import.meta.main) {
  try { main(process.argv.slice(2)); }
  catch (error) { console.error(error instanceof Error ? error.message : String(error)); process.exitCode = 1; }
}
