import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

// ibex resets module variables on every top-level data call. use the per-session
// provider for read identity, and allocate unique paths even for concurrent calls.
export function adaptState(dir: string) {
  function patch(file: string, edits: [string | RegExp, string][]) {
    const path = join(dir, file);
    let source = readFileSync(path, 'utf8');
    for (const [before, after] of edits) {
      const updated = source.replace(before, after);
      if (source === updated) throw Error('expected ' + before + ' in ' + file);
      source = updated;
    }
    writeFileSync(path, source);
  }

  const unique = "(await native.later<{ id: string }>({ op: 'dropBatch' })).id";
  patch('info.ts', [
    ['let pictures = 0;\n', ''],
    ['++pictures', unique],
  ]);
  patch('legacy.ts', [
    ['let uploads = 0;\n', ''],
    ['let spacePictures = 0;\n', ''],
    ['++uploads', unique],
    ['++spacePictures', unique],
    ['${folder}/${base}.jpg', '${folder}/image.jpg'],
    ['let triedInbox = false;', 'type ReadContext = { store: string; opening: boolean; ticket: string };'],
    ['  triedInbox = false;\n', ''],
    ['const showingLive = new Map<string, string>();\n', ''],
    ['  showingLive.clear();\n', ''],
    ['    const snapshot = ++roomRequest;\n    const store = snapshotStore;\n    if (store && !triedInbox) {\n      triedInbox = true;', [
      "    const { store, opening, ticket } = await native.later<ReadContext>({ op: 'readContext', screen: 'inbox', roomId: '' });",
      '    useStore(store);',
      '    const snapshot = ++roomRequest;',
      '    if (store && opening) {',
    ].join('\n')],
    ['      showingLive.delete(screen);', "      if (native?.available) await native.later({ op: 'readContext', screen, roomId });"],
    ['    const store = snapshotStore;\n    const opening = showingLive.get(screen) !== roomId;\n    showingLive.set(screen, roomId);', [
      "    const { store, ticket, opening } = await native.later<ReadContext>({ op: 'readContext', screen, roomId });",
      '    useStore(store);',
    ].join('\n')],
    ["op: 'messages', roomId, limit:", "op: 'messages', store, roomId, limit:"],
    ["op: 'rooms', filter, network,", "op: 'rooms', store, filter, network,"],
    // a settled invocation cannot deliver outstanding storage or reminder calls.
    ['function saveSnapshot(native: Native, store: string,', 'async function saveSnapshot(native: Native, ticket: string, store: string,'],
    ["void native.later({ op: 'saveSnapshot', store,", "await native.later({ op: 'saveSnapshot', ticket, store,"],
    [/saveSnapshot\(native, store,/g, 'await saveSnapshot(native, ticket, store,'],
    ['if (snapshot === latestRoomSnapshot) syncReminders(', 'if (snapshot === latestRoomSnapshot) await syncReminders('],
  ]);
}
