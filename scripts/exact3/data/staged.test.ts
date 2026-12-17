import { afterAll, beforeAll, describe, expect, mock, test } from 'bun:test';
import { copyFileSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { appearance } from '../../../apps/multiplexer/appearance';
import { sampleInbox } from '../../../apps/multiplexer/sample';
import { stageOriginal } from '../original';
import { stageOffline } from '../offline/stage';

const { EXACT_ROOT, EXACT_TS_TOOLS_DIR } = process.env;

// run the real compiler and the staged exports. only the device boundary is replaced.
describe.skipIf(!EXACT_ROOT || !EXACT_TS_TOOLS_DIR)('original sources on current exact', () => {
  const files = new Map<string, string>();
  const requests: string[] = [];
  const pending = new Map<string, { source: string; args: unknown[] }>();
  const prepared: string[] = [];
  let activeStore = '';
  let batch = 0;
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
        const echoes = () => [...pending.values()].filter(row => row.args[0] === req.roomId);
        switch (req.op) {
          case 'session':
            if (activeStore !== store) pending.clear();
            activeStore = store;
            return JSON.stringify({ userId: store ? 'sender' : '', store });
          case 'readContext':
            return JSON.stringify({ store, opening: false, ticket: String(requests.length), pending: echoes() });
          case 'saveSnapshot':
            expect(JSON.parse(req.text)).not.toHaveProperty('pending');
            return '{}';
          case 'dropBatch': return JSON.stringify({ id: String(++batch) });
          case 'mkdir': return '{}';
          case 'compressImage':
            prepared.push(req.destination);
            return JSON.stringify({ path: req.destination, type: 'image/jpeg', size: 50, width: 10, height: 10 });
          case 'composerSurface': return JSON.stringify({ desktop: false, groupedGlass: true });
          case 'sendOrigin': return JSON.stringify({ available: true, x: 11, width: 121, height: 60, bottom: 475 });
          case 'readFile': return JSON.stringify(files.has(req.path) ? { text: files.get(req.path) } : { code: 'ENOENT' });
          case 'writeFile': files.set(req.path, req.text); return JSON.stringify({ ok: true });
          case 'typing': return JSON.stringify({ room: req.roomId, active: true });
          case 'messages': return JSON.stringify({ atStart: true, firstUnread: '', settling: false, messages: [], pending: echoes() });
          case 'sendVoice':
          case 'send':
            pending.set(req.presentationId, req.echo);
            return JSON.stringify({ ok: true, id: req.presentationId });
          default: throw Error('unexpected request ' + req.op);
        }
      },
    }));
  }, 90_000);

  afterAll(() => {
    mock.restore();
    if (root) rmSync(root, { recursive: true, force: true });
  });

  test('the ios host admits the original screens and their native controls', () => {
    const check = Bun.spawnSync([resolve(EXACT_ROOT!, 'target/debug/exact'), 'check', 'ios', '--json'], { cwd: dir });
    const report = JSON.parse(check.stdout.toString());
    const errors = report.findings.filter((item: { severity: string }) => item.severity === 'error');
    expect(errors).toEqual([]);
    expect(report.verdict, check.stderr.toString()).toBe('pass');
    expect(check.exitCode).toBe(0);
  }, 90_000);

  test('dynamic bubble colors, typing pulses and reply motion survive migration', () => {
    const read = (name: string) => readFileSync(join(dir, name + '.contract'), 'utf8');

    // admission alone would also pass with a hardcoded tint or no animation.
    expect(read('bubble')).toContain('svg color=fill');
    expect(read('bubble')).toContain('fill="currentColor"');
    for (const delay of [0, 160, 320]) {
      expect(read('typing')).toContain(`pulseDot 1050ms ${delay}ms ease-in-out infinite both`);
    }
    expect(read('typing')).toContain('animation=(still ? "none"');
    expect(read('reply-focus')).toContain('screen-fade kind="reply"');
    expect(read('details')).not.toContain('kind="reply"');
    expect(read('attach')).toContain('transfer-ring width=size height=size fraction=fraction');
    expect(read('info')).toContain('grid-template-columns="repeat(3, 1fr)"');
    expect(read('info')).toContain('grid-template-columns="repeat(4, 1fr)"');
    expect(read('settings').match(/input type="checkbox" switch/g)).toHaveLength(2);
    expect(read('app')).toContain('transition=flightMotion');
    // the screen property alone leaves a pushed route with an extra back button.
    const routes = read('app');
    expect(routes).toContain('sample "/sample":');
    expect(routes).toContain('navigationBar="none" navigationScroll="sample-rooms"');
    expect(routes).toContain('testId="leave-sample" buttonStyle="glass"');
    expect(routes).toContain('derive replyHeight = max(84, viewport.height - replyBarHeight');
    expect(routes).toContain('camera "/room/:id/camera" fullscreen');
    expect(routes).toContain('portrait "/room/:id/portrait" fullscreen');
    expect(routes).toContain('photo "/room/:id/photo/:message" fullscreen');
    expect(routes).toContain('video "/room/:id/video/:message" fullscreen');
  });

  test('the existing composer and unread tracking keep their ios callbacks', () => {
    const source = readFileSync(join(dir, 'app.contract'), 'utf8');
    expect(source).toContain('interactive-widget="resizes-content"');
    expect(source).toContain('task initialTime mount:\n    after(1, step)');
    for (const file of ['app.contract', 'voice-members.contract']) {
      expect(readFileSync(join(dir, file), 'utf8')).toContain('sendId, session.userId, time.epochAtZero + performanceNow())');
    }
    expect(source).toContain('textarea id="composer"');
    expect(source).toContain('textarea id="sample-composer"');
    expect(source).not.toMatch(/textarea id="(?:sample-)?composer"[^]*?padding="13px 0"\s+border="none"\s+background-color="transparent"\s+line-height=1\.25/);
    expect(source).toContain('background-color=appearance.tint');
    const welcome = readFileSync(join(dir, 'welcome.contract'), 'utf8');
    expect(welcome).toContain('-exact-glass-tint=appearance.bubble');
    expect(welcome).toContain('assets/networks/${network}.png');
    expect(source).toContain('scroll-padding-bottom=(composerFocus || compactHeight ? 60 : 44)');
    expect(source).toContain('scrollIntoView("transcript", lastKey, block="end", behavior="smooth")');
    expect(source).toContain('view max-width="100%" opacity=(held == m.id || (flying && flightId == m.presentationId) ? 0 : 1):');
    expect(readFileSync(join(dir, 'send-members.contract'), 'utf8')).toContain('max(0, pageBounds.y - listFrame.y)');
    expect(readFileSync(join(dir, 'send-members.contract'), 'utf8')).toContain('scrollIntoView("transcript", id, block="end", behavior="smooth")');
    expect(readFileSync(join(dir, 'details-members.contract'), 'utf8')).toContain('scrollIntoView("transcript", lastKey, block="end", behavior="smooth")');
    expect(source).toContain('pasted=composerPaste');
    expect(source).toContain('bounds-reader measured=replyBarResized');
    expect(source).toContain('bounds-reader item=m.id exposed=sawMessage');
    expect(source).toContain('!m.isOwn && !seenUnread.includes(m.id)');
    const permissions = JSON.parse(readFileSync(join(dir, 'app.json'), 'utf8')).apple.permissions;
    expect(permissions.NSMicrophoneUsageDescription).toBeTruthy();
    expect(permissions.NSCameraUsageDescription).toBeTruthy();
    expect(permissions.NSContactsUsageDescription).toBeTruthy();
    expect(permissions.NSSpeechRecognitionUsageDescription).toBeTruthy();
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

  test('the simulator timeline cannot sign in, restore an account or replace the original module', () => {
    const scratch = mkdtempSync(join(tmpdir(), 'mux-offline-'));
    const matrix = join(dir, 'modules/matrix/ios/Matrix.swift');
    const file = join(scratch, 'Matrix.swift');
    const original = readFileSync(matrix, 'utf8');
    try {
      copyFileSync(matrix, file);
      stageOffline(scratch);
      const staged = readFileSync(file, 'utf8');
      expect(staged).toContain('offline.answer(request)');
      expect(staged).not.toMatch(/MatrixAccount\.restore|case "signIn"|exact3\.contract\.session/);
      expect(readFileSync(join(scratch, 'Offline.swift'), 'utf8')).toContain('#if !targetEnvironment(simulator)');
      expect(() => stageOffline(scratch)).toThrow('expected the staged original simulator module');
      expect(readFileSync(matrix, 'utf8')).toBe(original);
      const build = Bun.spawnSync(['bash', join(import.meta.dir, '../../build-mux3.sh'), 'device', 'offline']);
      expect(build.exitCode).toBe(2);
      expect(build.stderr.toString()).toContain('requires an iPhone simulator');
    } finally {
      rmSync(scratch, { recursive: true, force: true });
    }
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
    store = 'first-store';
    await api.currentSession();
    const messages = async (room: string) => (await api.loadMessages(room, true, 'Sample', 0, 'signal', 'thread')).messages;
    expect(await messages('room')).toEqual([]);
    for (const key of ['send-1', 'send-2']) {
      await api.sendMessage('room', 'hi', '', key, 'sender', 45);
    }
    await api.sendVoice('room', { recording: 'note', path: 'app:/tmp/voice/test.ogg', duration: 7400, size: 400,
      waveform: [0.1, 1], seconds: 7, bars: [] },
      'send-1', 'send-3', 'sender', 46);
    const rows = await messages('room');
    expect(rows.map((row: { presentationId: string }) => row.presentationId)).toEqual(['send-1', 'send-2', 'send-3']);
    expect(rows[2]).toMatchObject({ isAudio: true, hasReply: true, replyBody: 'hi' });
    expect((await messages('room')).map((row: { presentationId: string }) => row.presentationId))
      .toEqual(['send-1', 'send-2', 'send-3']);
    expect(await messages('other')).toEqual([]);
    store = 'another-store';
    await api.currentSession();
    store = '';
    await api.currentSession();
    expect(await messages('room')).toEqual([]);
  });

  test.skipIf(process.platform !== 'darwin')('native sends retire only on matching timeline ids, failure or session change', () => {
    // exercise the actual session owner without launching the ios app or contacting an account.
    const bridge = readFileSync(join(dir, 'modules/matrix/ios/MatrixBridge.swift'), 'utf8');
    const refusal = bridge.match(/^struct ExactNativeRefusal:[^]*?^}/m)?.[0];
    const delivery = bridge.match(/^@MainActor\nfinal class DeliveryState [^]*?^}/m)?.[0];
    const probe = `import Foundation
${refusal}
${delivery}
let delivery = DeliveryState()
delivery.session(["store": "first", "userId": "owner"])
let context = ["screen": "thread", "roomId": "room"]
let first = try delivery.read(context, token: 1)
let next = try delivery.read(context, token: 2)
precondition(first["opening"] as? Bool == true)
precondition(next["opening"] as? Bool == false)
precondition(!delivery.current(["ticket": "1", "roomId": "room"]))
precondition(delivery.current(["ticket": "2", "roomId": "room"]))
@MainActor func stage(_ id: String, _ token: UInt64) throws {
    let args: [Any] = ["room", "same message", "", id, "owner", 10]
    let echo: [String: Any] = ["source": "sendMessage", "args": args]
    try delivery.start(["roomId": "room", "presentationId": id, "echo": echo], token: token)
}
@MainActor func visible(_ room: String, _ ids: [String] = []) -> [String] {
    let reply = delivery.merge(["messages": ids.map { ["presentationId": $0] }], room: room)
    let rows = reply["pending"] as! [[String: Any]]
    return rows.map { ($0["args"] as! [Any])[3] as! String }
}
try stage("a", 3)
try stage("b", 4)
precondition(visible("other", ["a"]).isEmpty)
precondition(visible("room") == ["a", "b"])
precondition(visible("room", ["b"]) == ["a"])
delivery.failed(3)
precondition(visible("room").isEmpty)
try stage("c", 5)
delivery.session(["store": "second", "userId": "owner"])
precondition(visible("room").isEmpty)
`;
    const run = Bun.spawnSync(['swift', '-swift-version', '6', '-'], { stdin: Buffer.from(probe) });
    expect(run.exitCode, run.stderr.toString()).toBe(0);
  }, 30_000);

  test('two independently picked photos with the same name get separate originals and thumbnails', async () => {
    const api = await app();
    const stage = (key: string) => api.stageMedia([{ photo: true, file: {
      path: `app:/tmp/picked/${key}/thumbnail.jpg`, name: 'thumbnail.jpg', type: 'image/jpeg',
      width: 1200, height: 600, size: 80000,
    } }]);
    await Promise.all([stage('first'), stage('second')]);
    expect(batch).toBe(2);
    expect(new Set(prepared).size).toBe(4);
  });

  test('transcripts round-trip through the file bridge without overwriting another account', async () => {
    const api = await app();
    expect(await api.loadTranscripts('a')).toEqual([]);
    await api.saveTranscript('a', 'id', 'café', '');
    await api.saveTranscript('b', 'id', 'another message', '');
    expect(await api.loadTranscripts('a')).toEqual([{ key: 'id', text: 'café', problem: '' }]);
  });
});
