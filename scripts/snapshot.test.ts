import { expect, test } from 'bun:test';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

test('native snapshots are bounded, session-local and eligible for one day', () => {
  const source = readFileSync(join(import.meta.dir, '../apps/multiplexer/modules/apple/Matrix.swift'), 'utf8');
  const start = source.indexOf('    private static func snapshot(');
  const end = source.indexOf('\n    }', start);
  expect(start).toBeGreaterThan(0);
  const root = mkdtempSync(join(tmpdir(), 'mux-snapshot-'));
  try {
    writeFileSync(join(root, 'main.swift'), `
import Foundation
import CryptoKit

enum Cache {
${source.slice(start, end + 6).replace('private static', 'static')}
}

let files = FileManager.default
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let store = root.appendingPathComponent("device")
try files.createDirectory(at: store, withIntermediateDirectories: false)
func check(_ condition: Bool) { precondition(condition) }
func read(_ id: String) throws -> String { try Cache.snapshot(in: store, room: id, saving: nil) }
func save(_ id: String, _ value: String) throws { _ = try Cache.snapshot(in: store, room: id, saving: value) }
try check(read("") == "")
try save("", "inbox")
try save("../outside", "old")
let oldest = try files.contentsOfDirectory(at: store, includingPropertiesForKeys: nil).first { $0.lastPathComponent.hasPrefix("thread-") }!
try check(oldest.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
func age(_ hours: Double) throws {
    try files.setAttributes([.modificationDate: Date().addingTimeInterval(-3600 * hours)], ofItemAtPath: oldest.path)
}
try age(6)
try check(read("../outside") == "old")
try age(25)
try check(read("../outside") == "")
try save("../outside", "old")
try check(read("../outside") == "old")
try age(2)
for i in 0..<40 { try save(String(i), "new") }
try check(read("../outside") == "")
try check(read("39") == "new")
try check(read("") == "inbox")
try check(files.contentsOfDirectory(atPath: store.path).count == 41)
try files.removeItem(at: store)
try check(read("39") == "")
do { try save("39", "late"); fatalError("recreated signed-out store") } catch {}
`);
    const result = Bun.spawnSync(['swift', join(root, 'main.swift'), root]);
    expect(result.stderr.toString()).toBe('');
    expect(result.exitCode).toBe(0);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}, 30000);
