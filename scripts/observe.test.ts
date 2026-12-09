import { expect, test } from 'bun:test';
import { readFileSync, readdirSync } from 'node:fs';
import { resolve } from 'node:path';

const app = resolve(import.meta.dir, '../apps/multiplexer');
const read = (name: string) => readFileSync(resolve(app, name), 'utf8');
const manifest = JSON.parse(read('app.json'));
const config = manifest.moduleConfig.observe;
const contracts = readdirSync(app).filter(name => name.endsWith('.contract') && !name.endsWith('.test.contract')).map(read).join('\n');

test('the exporter recognizes every authored route template and uses the Mux project', () => {
  const routes = read('app.contract').split('routes nav\n')[1].split('\n\n')[0];
  const patterns = Array.from(routes.matchAll(/^\s*\w+ "(\/[^"]*)"$/gm), match => match[1]);
  expect(config.safeRoutePatterns.toSorted()).toEqual(patterns.toSorted());
  expect(config.projectId).toBe(JSON.parse(read('cloudsim.json')).projectId);
  expect(config.dispatchInDebug ?? false).toBe(false);
  expect(manifest.launch).toContain('observe');
});

test('authored diagnostics carry only fixed event names, known error messages and an explicit numeric rating', () => {
  const calls = contracts.split('\n').map(line => line.trim()).filter(line => /^observe(?:Attributes|Error|Feedback)?\(/.test(line));
  const errors = new Set<string>();
  for (const call of calls) {
    if (call.startsWith('observeError(')) {
      const match = /^observeError\("([^"]+)", "MuxOperationError"\)$/.exec(call);
      expect(match, call).not.toBeNull();
      errors.add(match![1]);
    } else if (call.startsWith('observeFeedback(')) {
      expect(call).toBe('observeFeedback("mux.experience", "", value, 0, 1)');
    } else {
      expect(call).toMatch(/^observe\("[a-z][a-z0-9_.]+"\)$/);
    }
  }
  expect(config.safeErrorMessages.toSorted()).toEqual([...errors].sort());
  expect(calls).toContain('observeFeedback("mux.experience", "", value, 0, 1)');
});
