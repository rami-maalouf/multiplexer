import { expect, test } from 'bun:test';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { stageSources } from './stage-exact3';

test('an Exact 3 port starts from a separate source tree without build or account state', () => {
  const root = mkdtempSync(join(tmpdir(), 'mux-exact3-'));
  const dir = join(root, 'port');
  try {
    const files = stageSources(dir);
    expect(files).toContain('app.contract');
    expect(files).toContain('inbox.contract');
    expect(files).toContain('camera-members.contract');
    expect(readFileSync(join(dir, 'app.forma'), 'utf8')).toMatch(/^forma multiplexer/);
    expect(JSON.parse(readFileSync(join(dir, 'app.json'), 'utf8')).packages).toEqual(
      expect.arrayContaining(['@exact/notifications', '@exact/clipboard']));
    expect(existsSync(join(dir, 'modules/apple/Matrix.swift'))).toBe(true);
    for (const name of ['.env.local', '.exact', 'target', 'modules/apple/MatrixSDKFFI.xcframework']) {
      expect(existsSync(join(dir, name))).toBe(false);
    }
    expect(() => stageSources(dir)).toThrow();
  } finally { rmSync(root, { recursive: true, force: true }); }
});
