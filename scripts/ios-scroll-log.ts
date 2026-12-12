import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

type Installation = { name: string; bundleVersion: string; bundleIdentifier: string };

export function scrollLogBundle(apps: Installation[], build: string, identifier?: string): string {
  const matches = apps.filter(app => app.name === 'Mux' && app.bundleVersion === build
    && (identifier === undefined || app.bundleIdentifier === identifier));
  if (matches.length !== 1 || !matches[0].bundleIdentifier) {
    throw new Error(`expected exactly one installed copy of Mux build ${build}, found ${matches.length}`);
  }
  return matches[0].bundleIdentifier;
}

// use only with approval for the selected phone's numeric scroll log.
function readScrollLog(args: string[]) {
  const [device, build, identifier] = args;
  if (args.length < 2 || args.length > 3 || !device || device.startsWith('-') || !/^[1-9]\d*$/.test(build)) {
    throw new Error('usage: bun scripts/ios-scroll-log.ts <device> <build> [bundle-id]');
  }
  function query(...command: string[]) {
    const result = Bun.spawnSync(['xcrun', 'devicectl', 'device', ...command, '--device', device,
      '--timeout', '20', '--quiet'], { stdout: 'pipe', stderr: 'pipe' });
    if (result.exitCode !== 0) {
      const code = result.stderr.toString().match(/CoreDeviceError error (\d+)/)?.[1];
      const action = command[0] === 'info' ? 'identify' : 'read the scroll log for';
      throw new Error(`could not ${action} Mux build ${build}` + (code ? ` (CoreDevice error ${code})` : ''));
    }
    return result.stdout.toString();
  }
  const info = query('info', 'apps', '--filter', `name == 'Mux' AND bundleVersion == '${build}'`, '--json-output', '/dev/stdout');
  const bundle = scrollLogBundle(JSON.parse(info).result.apps, build, identifier);
  const dir = mkdtempSync(join(tmpdir(), 'mux-scroll-'));
  try {
    const path = join(dir, 'scroll-return.log');
    query('copy', 'from', '--domain-type', 'appDataContainer', '--domain-identifier', bundle,
      '--source', 'Library/Caches/scroll-return.log', '--destination', path);
    process.stdout.write(readFileSync(path));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

if (import.meta.main) {
  try { readScrollLog(Bun.argv.slice(2)); }
  catch (error) {
    console.error(error instanceof Error ? error.message : 'could not collect the scroll log');
    process.exitCode = 1;
  }
}
