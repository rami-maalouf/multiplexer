import { loadIOSConfig, repositoryRoot } from './ios-config.ts';
import { previewIOS } from './preview-ios.ts';

const origin = 'https://appdrop.app';
const id = 'nb2nfrv68c';
const bundleId = 'com.ramimaalouf.multiplexer';
const teamId = '3V2UU7RRK9';
// appdrop exposes the selected team's name; the archive check uses its apple team id.
const teamName = 'Rami Maalouf';
export const previewURL = `${origin}/d/${id}`;

type Drop = { id: string; bundleId: string; version: string; revision: number; adhoc?: { teamName?: string } };

async function readDrop(): Promise<Drop> {
  const response = await fetch(`${origin}/api/drops/${id}`, { cache: 'no-store', redirect: 'error', signal: AbortSignal.timeout(15000) });
  if (!response.ok) throw new Error(`could not check the main preview (HTTP ${response.status})`);
  return response.json();
}

export function checkDrop(drop: Drop): void {
  if (drop.id !== id || drop.bundleId !== bundleId || !/^[0-9]+$/.test(drop.version)
      || !Number.isSafeInteger(drop.revision) || drop.revision < 1) {
    throw new Error('unexpected identity or release metadata on the main preview');
  }
  if (drop.adhoc?.teamName !== teamName) {
    throw new Error(`build ${drop.version}, revision ${drop.revision}: enable “People you approve” with Apple team ${teamId} on ${previewURL} before publishing`);
  }
}

const release = {
  readDrop,
  build: previewIOS,
  upload(ipa: string) {
    const result = Bun.spawnSync(['bunx', 'appdrop@0.12.0', ipa, '--origin', origin, '--update', previewURL],
      { cwd: repositoryRoot, stdout: 'pipe', stderr: 'inherit' });
    if (result.exitCode !== 0) throw new Error('AppDrop update failed; check the existing link before retrying');
  },
};

export async function publishPreview(build: string, operations = release): Promise<void> {
  if (!/^[1-9]\d*$/.test(build)) throw new Error('provide a positive integer build number');
  const current = await operations.readDrop();
  checkDrop(current);
  if (BigInt(build) <= BigInt(current.version)) throw new Error(`choose a build above ${current.version}`);
  const ipa = operations.build([build]);
  const ready = await operations.readDrop();
  checkDrop(ready);
  if (ready.revision !== current.revision || ready.version !== current.version) {
    throw new Error('main preview changed during packaging; check its current release before retrying');
  }
  operations.upload(ipa);
  const published = await operations.readDrop();
  checkDrop(published);
  if (published.version !== build || published.revision <= current.revision) {
    throw new Error('upload returned but the expected owner-signed release could not be confirmed; inspect the link before retrying');
  }
  console.log(`Mux build ${build}, revision ${published.revision}: ${previewURL}`);
}

if (import.meta.main) {
  try {
    const args = process.argv.slice(2);
    if (args.length !== 1) throw new Error('usage: bun scripts/publish-ios-preview.ts --check | <next-build-number>');
    if (args[0] === '--check') {
      const drop = await readDrop();
      checkDrop(drop);
      console.log(`Mux build ${drop.version}, revision ${drop.revision}, People you approve (${drop.adhoc?.teamName}): ${previewURL}`);
    } else {
      const config = loadIOSConfig();
      if (config.bundleId !== bundleId || config.teamId !== teamId) throw new Error('shared releases require the original Mux bundle and Apple team');
      const branch = Bun.spawnSync(['git', 'branch', '--show-current'], { cwd: repositoryRoot });
      if (branch.exitCode !== 0 || branch.stdout.toString().trim() !== 'main') throw new Error('publish the shared iPhone preview from main');
      await publishPreview(args[0]);
    }
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error));
    process.exitCode = 1;
  }
}
