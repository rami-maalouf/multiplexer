import { expect, test } from 'bun:test';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { migrationSummary, stageSources } from './stage-exact3';

test('an Exact 3 port starts from a separate source tree without build or account state', () => {
  const root = mkdtempSync(join(tmpdir(), 'mux-exact3-'));
  const dir = join(root, 'port');
  try {
    const files = stageSources(dir);
    expect(files).toContain('app.contract');
    expect(files).toContain('inbox.contract');
    expect(files).toContain('camera-members.contract');
    expect(readFileSync(join(dir, 'app.forma'), 'utf8')).toMatch(/^forma multiplexer/);
    const config = JSON.parse(readFileSync(join(dir, 'app.json'), 'utf8'));
    expect(config.grants.filter((grant: string) => grant === 'clipboard.write')).toHaveLength(1);
    expect(config.packages).toEqual(
      expect.arrayContaining(['@exact/notifications', '@exact/clipboard']));
    expect(existsSync(join(dir, 'modules/apple/Matrix.swift'))).toBe(true);
    for (const name of ['.env.local', '.exact', 'extensions', 'target', 'modules/apple/MatrixSDKFFI.xcframework']) {
      expect(existsSync(join(dir, name))).toBe(false);
    }
    expect(() => stageSources(dir)).toThrow();
  } finally { rmSync(root, { recursive: true, force: true }); }
});

test('the port check lists every blocked import and export, including repeated modules', () => {
  const media = {
    id: 'contract-use-standard-unavailable', line: 5, col: 1,
    message: '`use getUserMedia from "@exact/media-capture"`: standard module `@exact/media-capture` is not available',
  };
  const report = [
    { ...media, file: '/tmp/one/voice.contract' },
    { ...media, file: 'camera.contract' },
    { file: 'app.contract', id: 'contract-use-unknown', line: 3, col: 5,
      message: '`@exact/clipboard` declares no component or timeline `ClipboardItem`; available shapes: `ClipboardText`' },
    { file: 'app.contract', id: 'new-finding', line: 10, col: 4, message: 'source excerpt' },
  ];
  expect(migrationSummary(JSON.stringify(report))).toBe([
    'Unavailable imports (2)',
    '  @exact/media-capture  voice.contract:5:1',
    '  @exact/media-capture  camera.contract:5:1',
    'Missing exports (1)',
    '  @exact/clipboard.ClipboardItem  app.contract:3:5',
    'Other diagnostics (1)',
    '  new-finding  app.contract:10:4',
  ].join('\n'));
});

test('a changed compiler format cannot turn a failure into a clean import report', () => {
  expect(migrationSummary('[]')).toBe('');
  const changed = [{ file: 'app.contract', id: 'contract-use-unknown', line: 4, col: 5, message: 'changed' }];
  expect(migrationSummary(JSON.stringify(changed))).toBe('Other diagnostics (1)\n  contract-use-unknown  app.contract:4:5');
  for (const invalid of ['not JSON', '{}', '[null]']) {
    expect(migrationSummary(invalid)).toContain('Could not summarize');
  }
});
