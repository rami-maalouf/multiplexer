import { afterAll, beforeAll, describe, expect, mock, test } from 'bun:test';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { appearance } from '../../../apps/multiplexer/appearance';
import { sampleInbox } from '../../../apps/multiplexer/sample';
import { stageOriginal } from '../original';

const { EXACT_ROOT, EXACT_TS_TOOLS_DIR } = process.env;

// run the real compiler and the staged exports. only the device boundary is replaced.
describe.skipIf(!EXACT_ROOT || !EXACT_TS_TOOLS_DIR)('original sources on current exact', () => {
  const files = new Map<string, string>();
  const requests: string[] = [];
  let root: string;
  let dir: string;
  let store = '';
  const app = () => import(join(dir, 'app.ts'));

  beforeAll(() => {
    root = mkdtempSync(join(tmpdir(), 'mux-original-'));
    dir = join(root, 'app');
    const bin = resolve(EXACT_ROOT!, 'target/debug');
    stageOriginal(bin, dir);
    const compiled = Bun.spawnSync([join(bin, 'contract'), 'build', 'app.contract', '--target', 'ios', '--json', '--errors-only'], { cwd: dir });
    expect(compiled.exitCode, compiled.stderr.toString() + compiled.stdout.toString()).toBe(0);
    mock.module('local/alerts', () => ({
      showNotification: () => false, closeNotification: () => false, clearAppBadge: () => false,
      setAppBadge: () => false, notificationStatus: () => ({ state: 'denied' }),
    }));
    mock.module('local/pasteboard', () => ({ copyCachedPhoto: () => false }));
    mock.module('local/matrix', () => ({
      async ask({ request }: { request: string }) {
        const req = JSON.parse(request);
        requests.push(req.op);
        switch (req.op) {
          case 'session': return JSON.stringify({ userId: '', store });
          case 'composerSurface': return JSON.stringify({ desktop: false, groupedGlass: true });
          case 'sendOrigin': return JSON.stringify({ available: true, x: 11, width: 121, height: 60, bottom: 475 });
          case 'readFile': return JSON.stringify(files.has(req.path) ? { text: files.get(req.path) } : { code: 'ENOENT' });
          case 'writeFile': files.set(req.path, req.text); return JSON.stringify({ ok: true });
          case 'typing': return JSON.stringify({ room: req.roomId, active: true });
          case 'messages': return JSON.stringify({ atStart: true, firstUnread: '', settling: false, messages: [] });
          case 'sendVoice':
          case 'send': return JSON.stringify({ ok: true, id: req.presentationId });
          default: throw Error('unexpected request ' + req.op);
        }
      },
    }));
  }, 90_000);

  afterAll(() => {
    mock.restore();
    if (root) rmSync(root, { recursive: true, force: true });
  });

  test('the staged app is separate from shipping sessions, feedback and distribution', () => {
    const manifest = JSON.parse(readFileSync(join(dir, 'app.json'), 'utf8'));
    expect(manifest.id).toBe('com.ramimaalouf.multiplexer.exact3.contract');
    expect(manifest.app.id).toBe(manifest.id);
    expect(manifest.launch).not.toContain('observe');
    expect(manifest.moduleConfig.observe).toBeUndefined();
    expect(manifest.deploy).toBeUndefined();
    expect(manifest.env).toBeUndefined();
    const matrix = readFileSync(join(dir, 'modules/matrix/ios/Matrix.swift'), 'utf8');
    expect(matrix).toContain('SessionKeychain(service: "' + manifest.id + '.session")');
    expect(matrix).not.toContain('IOSPushConfiguration.sessionService(');
  });

  test('the offline inbox and appearance match the shipping data without any device call', async () => {
    const api = await app();
    const count = requests.length;
    for (const active of [false, true]) expect(await api.sampleInbox(active, 70000)).toEqual(sampleInbox(active, 70000));
    expect(await api.loadAppearance('#6789ab')).toEqual(appearance('#6789ab'));
    expect(requests).toHaveLength(count);
    expect(readFileSync(join(dir, 'legacy.ts'), 'utf8')).toContain("const KLIPY_KEY: string = '';");
  });

  test('the original composer receives the native keyboard-adjusted position and typing state', async () => {
    const api = await app();
    expect(await api.composerSurface()).toEqual({ desktop: false, groupedGlass: true });
    expect(await api.sendOrigin('token')).toEqual({ available: true, x: 11, width: 121, height: 60, bottom: 475 });
    expect(await api.loadTyping('room')).toEqual({ room: 'room', active: true });
  });

  test('identical texts and a voice reply survive acknowledgement until the session changes', async () => {
    const api = await app();
    const messages = async (room: string) => (await api.loadMessages(room, true, 'Sample', 0, 'signal', 'thread')).messages;
    expect(await messages('room')).toEqual([]);
    for (const key of ['send-1', 'send-2']) {
      await api.sendMessage('room', 'hi', '', key, 'sender', 45);
    }
    await api.sendVoice('room', { path: 'app:/tmp/voice/test.ogg', duration: 7400, size: 400, waveform: [0.1, 1] },
      'send-1', 'send-3', 'sender', 46);
    const rows = await messages('room');
    expect(rows.map((row: { presentationId: string }) => row.presentationId)).toEqual(['send-1', 'send-2', 'send-3']);
    expect(rows[2]).toMatchObject({ isAudio: true, hasReply: true, replyBody: 'hi' });
    expect(await messages('other')).toEqual([]);
    store = 'another-store';
    await api.currentSession();
    store = '';
    await api.currentSession();
    expect(await messages('room')).toEqual([]);
  });

  test('transcripts round-trip through the file bridge without overwriting another account', async () => {
    const api = await app();
    expect(await api.loadTranscripts('a')).toEqual([]);
    await api.saveTranscript('a', 'id', 'café', '');
    await api.saveTranscript('b', 'id', 'another message', '');
    expect(await api.loadTranscripts('a')).toEqual([{ key: 'id', text: 'café', problem: '' }]);
  });
});
