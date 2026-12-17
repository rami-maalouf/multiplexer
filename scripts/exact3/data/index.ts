import { copyFileSync, existsSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { expandEmojiProperties } from './unicode';
import { adaptState } from './state';

export function adaptData(dir: string, bin: string) {
  const entry = join(dir, 'app.ts');
  const legacy = join(dir, 'legacy.ts');
  if (existsSync(entry)) renameSync(entry, legacy);
  const view = join(dir, 'app.contract');
  const updates = readFileSync(join(import.meta.dir, 'updates.contract'), 'utf8');
  writeFileSync(view, 'use updates, MatrixRevisions from "local/matrix"\n' +
    readFileSync(view, 'utf8').replace(/  resource session = currentSession\(\).*\n/, '$&' + updates));
  const types = join(dir, 'app.contract.d.ts');
  const check = Bun.spawnSync([join(bin, 'contract'), 'types', 'app.contract', '-o', types], { cwd: dir });
  if (check.exitCode !== 0) throw Error(check.stderr.toString() + check.stdout.toString());
  const names = [...readFileSync(types, 'utf8').matchAll(/^\/\/   export (\w+):/gm)].map(m => m[1]);
  if (!names.length) throw Error('no source signatures');
  copyFileSync(join(import.meta.dir, 'runtime.ts.in'), join(dir, 'runtime.ts'));
  copyFileSync(join(import.meta.dir, 'outgoing.ts.in'), join(dir, 'outgoing.ts'));

  type Edit = [string | RegExp, string];
  function patch(file: string, edits: Edit[]) {
    const path = join(dir, file);
    let source = readFileSync(path, 'utf8');
    for (const [pattern, replacement] of edits) {
      const next = source.replace(pattern, replacement);
      if (source === next) throw Error('expected ' + pattern + ' in ' + file);
      source = next;
    }
    writeFileSync(path, source);
  }

  // exact exposes typed asynchronous calls. topic subscriptions are now in updates.contract.
  const watches: Edit = [/^ +(?:if \([^\n]*?\) )?native\.watch\([^;\n]*\);(?: \/\/[^\n]*)?\n/gm, ''];
  const imports: Edit = [/from '(\.\/[\w-]+)\.ts'/g, "from '$1'"];
  // ibex needs a provably numeric array index even in a map callback. preserve negative
  // predecessor lookups: .at(-1) there would join the first and last messages in a thread.
  const indices: Edit = [/\b(rows|order|answer\.messages|answer\.rooms|hit|chars|escaped)\[([ijk])( [+-] 1)?\]/g, '$1[+$2$3]'];
  const pattern = readFileSync(legacy, 'utf8').match(/^const EMOJI = .*;$/m)?.[0];
  if (!pattern) throw Error('missing emoji detection pattern');
  patch('legacy.ts', [
    [pattern, expandEmojiProperties(pattern)],
    // browser routing now lives in the foreground provider. this probe never embeds keys.
    ["import { appLinkSources } from './app-links.ts';\n", ''],
    ['  ...appLinkSources,\n', ''],
    ["import.meta.env.KLIPY_KEY ?? ''", "''"],
    [/\(globalThis as \{ scheduler.*;/, "native.later<void>({ op: 'yield' });"],
    ["import type { Answer, Overlay, Result, Sources, Storage } from './app.contract.d.ts';", "import type { Overlay, Result } from './app.contract.d.ts';\nimport { type Sources, type Storage, native } from './runtime';"],
    ['type Native = NonNullable<Parameters<Answer>[4]>;', 'type Native = typeof native;'],
    ['const sources: Sources = {', 'export const sources: Sources = {'],
    [/export const answer: Answer[^]*?sources\[source\]\(args, store, storage, native\);/, ''],
    [/^(  (?:sendOrigin|resolveNotification|currentSession|composerSurface): )(.*?): (Result<'.*?'>) =>/gm, '$1async $2: Promise<$3> =>'],
    [/native!?\.call\(/g,'await native.later('],
    imports, watches, indices,
    ['names[names.length - 1]', 'names.at(-1)!'],
    // dynamic string keys are accepted on maps. persisted files remain objects.
    ['problems[answer.problem]', 'new Map(Object.entries(problems)).get(answer.problem)'],
    ['let scheduled: Record<string, number> = {};', 'let scheduled = new Map<string, number>();'],
    ['scheduled = JSON.parse(new TextDecoder().decode(await storage.fs.readFile(SCHEDULED)))', 'scheduled = new Map(Object.entries(JSON.parse(new TextDecoder().decode(await storage.fs.readFile(SCHEDULED)))))'],
    ['Object.keys(scheduled)', 'scheduled.keys()'],
    ['delete scheduled[id]', 'scheduled.delete(id)'],
    ['scheduled[r.id] !==', 'scheduled.get(r.id) !=='],
    ['scheduled[r.id] = r.reminder', 'scheduled.set(r.id, r.reminder)'],
    ['JSON.stringify(scheduled)', 'JSON.stringify(Object.fromEntries(scheduled))'],
    ['(await readTranscripts(storage))[userId]', 'new Map(Object.entries(await readTranscripts(storage))).get(userId)'],
    ['const all = await readTranscripts(storage);', 'const all = new Map(Object.entries(await readTranscripts(storage)));'],
    ['all[userId] ??', 'all.get(userId) ??'],
    ['all[userId] = mine', 'all.set(userId, mine)'],
    ['JSON.stringify(all)', 'JSON.stringify(Object.fromEntries(all))'],
    [/const sizes = \(\['hd'.*;/, 'const sizes = [g?.file.hd?.gif, g?.file.md?.gif, g?.file.sm?.gif, g?.file.xs?.gif].filter((item): item is KlipyFile => !!item);'],
  ]);
  patch('info.ts', [
    ["import type { Result, Sources } from './app.contract.d.ts';", "import type { Result } from './app.contract.d.ts';\nimport type { Sources } from './runtime.ts';"],
    watches,
  ]);
  patch('limits.ts', [
    [/const (EDIT_MS|DELETE_MS): Record<string, number> = (\{.*\});/g, 'const $1 = new Map(Object.entries($2));'],
    [/(EDIT_MS|DELETE_MS)\[network\]/g, '$1.get(network)!'],
  ]);
  patch('desktop-files.ts', [
    [/mime\[(name\.split.*)\] \?\?/, 'new Map(Object.entries(mime)).get($1) ??'],
  ]);
  patch('emoji-rows.ts', [imports]);
  patch('reply-threads.ts', [indices]);
  patch('network-profiles.ts', [indices]);
  patch('search.ts', [indices, ['runs[runs.length - 1]', 'runs.at(-1)']]);
  patch('sample.ts', [['lines[lines.length - 1]', 'lines.at(-1)!']]);
  patch('appearance.ts', [['0.0722][i]', '0.0722][+i]']]);

  // current exact binds a named function for each source and checks each result shape.
  const source = names.map(name => ['loadMessages', 'sendMessage', 'sendVoice'].includes(name)
    ? `export { ${name} } from './outgoing';`
    : `export const ${name}: TypeScriptSources['${name}'] = (...args) => sources.${name}(args, undefined, storage, native);`);
  writeFileSync(entry, `import { native, storage } from './runtime';
import type { TypeScriptSources } from './app.contract.d.ts';
import { sources } from './legacy';
${source.join('\n')}
`);
  adaptState(dir);
}
