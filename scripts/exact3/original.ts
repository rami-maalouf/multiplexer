// check the actual app against the current ios host. the separate swiftui preview
// cannot answer whether the original components are supported.
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { migrateSources } from '../stage-exact3';
import { adaptMedia } from './media';
import { adaptSystem } from './system';
import { adaptApple } from './apple';
import { adaptData } from './data';
import { adaptInteraction } from './interaction';
import { adaptPresentation } from './presentation';
import { adaptLayout } from './layout';
import { adaptActions, adaptContracts } from './contracts';

export function stageOriginal(bin: string, dir: string) {
  migrateSources(dir, bin);
  adaptMedia(dir);
  adaptSystem(dir);
  adaptContracts(dir);
  adaptActions(dir);
  adaptApple(dir);
  adaptInteraction(dir);
  adaptPresentation(dir);
  adaptLayout(dir);
  adaptData(dir, bin);
}

type Finding = { severity: string; message: string; range?: { file: string; line: number } };

function run(checkout: string, dir: string) {
  const bin = resolve(checkout, 'target/debug');
  if (existsSync(dir)) throw Error('choose a new output directory');
  for (const tool of ['contract', 'exact']) {
    if (!existsSync(join(bin, tool))) throw Error('missing ' + join(bin, tool));
  }
  stageOriginal(bin, dir);
  const check = (tool: string, args: string[], name: string) => {
    const step = Bun.spawnSync([join(bin, tool), ...args, '--json'], { cwd: dir, stderr: 'inherit' });
    const file = join(dir, name + '.json');
    writeFileSync(file, step.stdout);
    console.log(name + ' exited with ' + step.exitCode + '. Report saved in ' + file);
    if (step.exitCode !== 0) process.exitCode = 1;
    return JSON.parse(readFileSync(file, 'utf8'));
  };
  const compiler = check('contract', ['build', 'app.contract', '--target', 'ios', '--errors-only'], 'contract-ios');
  if (!Array.isArray(compiler) || compiler.length || process.exitCode) throw Error('original source compilation failed');
  const report = check('exact', ['check', 'ios'], 'host-ios');
  if (!Array.isArray(report.findings)) throw Error('host report has no findings array');
  const errors = report.findings.filter((item: Finding) => item.severity === 'error');
  for (const error of errors) {
    console.log((error.range ? error.range.file + ':' + error.range.line + ' ' : '') + error.message.split('\n')[0]);
  }
  if (errors.length || report.verdict !== 'pass') {
    throw Error('original screens cannot run on this host (' + errors.length + ' errors)');
  }
}

if (import.meta.main) {
  const [checkout, out] = Bun.argv.slice(2);
  if (!checkout || !out) throw Error('usage: bun scripts/exact3/original.ts <exact-checkout> <new-directory>');
  try { run(checkout, resolve(out)); }
  catch (error) { console.error(error instanceof Error ? error.message : String(error)); process.exitCode = 1; }
}
