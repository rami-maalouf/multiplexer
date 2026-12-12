import { copyFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';

const app = resolve(import.meta.dir, '../apps/multiplexer');

// stage only versioned inputs. never copy a signing profile, local keys or native build products.
export function stageSources(destination: string) {
  const files = Bun.spawnSync(['git', 'ls-files', '-z', '--', '*.contract', '*.ts', 'app.json',
    'app.tamber', 'assets', 'strings', 'modules/apple', 'extensions', 'PrivacyInfo.xcprivacy'], { cwd: app });
  if (files.exitCode) throw new Error(files.stderr.toString());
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
  writeFileSync(manifest, JSON.stringify(config, null, 2) + '\n');
  const theme = readFileSync(join(destination, 'app.tamber'), 'utf8');
  writeFileSync(join(destination, 'app.forma'), theme.replace(/^tamber /, 'forma '));
  return paths.filter(file => file.endsWith('.contract'));
}

function main(args: string[]) {
  if (args.length !== 2) throw new Error('usage: bun scripts/stage-exact3.ts <exact3-checkout> <new-directory>');
  const bin = resolve(args[0], 'target/debug');
  const cwd = resolve(args[1]);
  if (existsSync(cwd)) throw new Error('destination exists, choose a new directory');
  for (const name of ['contract', 'exact']) {
    if (!existsSync(join(bin, name))) throw new Error(`build the Exact 3 ${name} binary first`);
  }
  const files = stageSources(cwd);
  console.log(`Staging ${files.length} contracts in ${cwd}`);
  for (const file of files) {
    const step = Bun.spawnSync([join(bin, 'contract'), 'migrate', file], { cwd });
    if (step.exitCode) throw new Error(`${file}: ${step.stderr}${step.stdout}`);
  }
  // the planner reports only the first failed import. retain every compiler finding too.
  const checks = [
    ['contract', 'build', 'app.contract', '--target', 'ios', '--json', '--errors-only'],
    ['exact', 'build', 'ios', '--plan', '--sdk', 'simulator', '--json'],
  ];
  for (const [name, ...args] of checks) {
    const result = Bun.spawnSync([join(bin, name), ...args], { cwd, stderr: 'inherit' });
    const report = join(cwd, name + '-ios.json');
    writeFileSync(report, result.stdout);
    console.log(`${name} exited with ${result.exitCode}. Report saved in ${report}`);
    if (result.exitCode) process.exitCode = 1;
  }
}

if (import.meta.main) {
  try { main(process.argv.slice(2)); }
  catch (error) { console.error(error instanceof Error ? error.message : String(error)); process.exitCode = 1; }
}
