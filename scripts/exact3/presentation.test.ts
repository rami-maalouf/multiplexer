import { expect, test } from 'bun:test';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const root = process.env.EXACT_ROOT;

test.skipIf(!root)('send later keeps a local wall time in either edit order', () => {
  const cwd = mkdtempSync(join(tmpdir(), 'mux-schedule-'));
  try {
    const actions = readFileSync(join(import.meta.dir, 'presentation/schedule.contract'), 'utf8');
    const midnight = Date.parse('2026-01-01T00:05:00Z');
    writeFileSync(join(cwd, 'app.json'), JSON.stringify({ app: { id: 'org.example.schedule', name: 'Schedule' } }));
    writeFileSync(join(cwd, 'app.contract'), `type Time = {
  utcOffset: number,
}
component App:
  derive time = Time(utcOffset=-300)
  derive shown = ${midnight}
  state laterWhen = ""
  state saved = ""
${actions}
  action save:
    saved = laterWhen
  view:
    column:
      button "Pick date" testId="date" press=pickLaterDay("2028-02-29")
      button "Pick time" testId="time" press=pickLater("00:04")
      button "Save" testId="save" press=save
`);
    writeFileSync(join(cwd, 'app.test.contract'), `test "pick time first on the previous local day":
  tap "time"
  expect state laterWhen == "2025-12-31T00:04"
  tap "date"
  expect state laterWhen == "2028-02-29T00:04"
test "pick the date first, then confirm":
  tap "date"
  expect state laterWhen == "2028-02-29T19:05"
  tap "time"
  tap "save"
  expect state saved == "2028-02-29T00:04"
`);
    for (const args of [['check', 'ios'], ['test']]) {
      const run = Bun.spawnSync([join(root!, 'target/debug/exact'), ...args, '--json'], { cwd });
      expect(run.exitCode, run.stderr.toString() + run.stdout.toString()).toBe(0);
      const report = JSON.parse(run.stdout.toString());
      expect(report.verdict).toBe('pass');
      if (args[0] === 'test') expect(report.result.tests).toHaveLength(2);
    }
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
});
