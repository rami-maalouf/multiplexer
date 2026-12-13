import { cpSync, mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { Fixture, waitFor } from './fixture';

// run only on a new simulator in an isolated device set. never target a booted personal device.
const app = resolve(import.meta.dir, '../../research/mux3/Mux.app');
const bundle = 'org.exact.skeleton.mux3-core.development';
const peer = 'org.exact.skeleton.mux3-peer.tests';
const receiver = 'org.example.mux3.paste-test';
if (!await Bun.file(join(app, 'Info.plist')).exists()) throw Error('run scripts/build-mux3.sh first');
const scratch = mkdtempSync(join(process.env.MUX3_TEST_TMPDIR || tmpdir(), 'mux3-ios-'));
const devices = join(scratch, 'devices');
const state = mkdtempSync(join(tmpdir(), 'mux3-driver-'));
mkdirSync(devices);
const fixture = new Fixture(scratch);
let phone = '';
const env = { ...process.env, AGENT_DEVICE_STATE_DIR: state, AGENT_DEVICE_IOS_SIMULATOR_DEVICE_SET: devices };
const driver = ['bunx', 'agent-device@0.21.46'];
const args = (...words: string[]) => [...driver, ...words, '--session', 'mux-parity', '--udid', phone,
  '--platform', 'ios', '--ios-simulator-device-set', devices];

function run(command: string[], label: string, optional = false) {
  const result = Bun.spawnSync(command, { env, timeout: 240_000 });
  if (!optional && result.exitCode !== 0) {
    const detail = label === 'open' || label.startsWith('simctl') ? result.stderr.toString().slice(0, 360) : '';
    throw Error(label + ' failed (' + result.exitCode + ') ' + detail);
  }
  return result.stdout.toString().trim();
}
const sim = (...words: string[]) => run(['xcrun', 'simctl', '--set', devices, ...words], 'simctl ' + words[0]);
const drive = (...words: string[]) => run(args(...words), 'agent-device ' + words[0]);

type Node = {
  ref: string, kind: string, depth: number, label?: string, placeholder?: string, value?: string,
  enabled?: boolean, hittable?: boolean, rect?: { x: number, y: number, width: number, height: number }
};
function nodes(): Node[] {
  const json = run(args('snapshot', '--force-full', '--json'), 'snapshot', true);
  if (!json.startsWith('{')) return [];
  return JSON.parse(json).data?.nodes ?? [];
}

// the simulator can expose the same swiftui menu as a regular button after an app switch.
const inboxMenuRoles = ['popupbutton', 'button'];

async function find(label: string, kind?: string | string[], exact = false, timeout?: number) {
  const kinds = typeof kind === 'string' ? [kind] : kind;
  let match: Node | undefined;
  await waitFor(label, async () => {
    match = nodes().find(n => (!kinds || kinds.includes(n.kind)) && n.enabled !== false &&
      [n.label, n.placeholder].some(value => exact ? value === label : value?.includes(label)));
    return !!match;
  }, timeout);
  return match!;
}

async function press(label: string, kind: string | string[] = 'button', exact = false) {
  const node = await find(label, kind, exact);
  drive('press', '@' + node.ref);
  await Bun.sleep(300);
}

async function type(field: string, text: string, kind = field === 'Message' ? 'text-view' : 'text-field') {
  await press(field, kind);
  drive('type', text);
}

async function fillSecret(field: string, text: string) {
  const input = await find(field, 'securetextfield');
  const fill = Bun.spawnSync(args('fill', '@' + input.ref, '--text-stdin', '--no-record'), {
    env, stdin: Buffer.from(text), timeout: 60_000,
  });
  if (fill.exitCode !== 0) throw Error('failed to enter ' + field + ' (' + fill.exitCode + ')');
}

function launch(id: string) {
  const receipt = sim('launch', phone, id);
  const pid = receipt.match(/: (\d+)$/)?.[1];
  if (!pid || !receipt.startsWith(id + ':')) throw Error('missing simulator launch receipt');
  return pid;
}

async function open(id: string) {
  const pid = launch(id);
  run(args('open', id, '--foreground'), 'open');
  return pid;
}

async function signIn(name: 'test1' | 'test2') {
  const { server, user, password } = fixture.login(name);
  await press('Sign in with Matrix');
  await type('Homeserver', server);
  await type('Username', user);
  await fillSecret('Password', password);
  await press('Sign in', 'button', true);
  // a new matrix device also has to initialize encryption and finish its first sync.
  await find('Ferry plans', 'button', false, 120_000);
}

async function openChat(name: string, state: 'live' | 'offline' = 'live') {
  // a different chat's preview can mention the same name. tap the settled title row we checked.
  const { node } = await stableTarget(state + ' row for ' + name, (n, tree) =>
    n.kind === 'button' && (n.label === name || n.label?.startsWith(name + ', ') === true) &&
    tree.some(item => item.kind === 'button' && item.label === 'Retry') === (state === 'offline'));
  drive('press', '@' + node.ref, '--settle');
  await find('Chat info, ' + name, 'button');
}

async function restartOffline(name: string, from: 'background' | 'foreground') {
  // a foreground termination gives ios no opportunity to save a scene.
  if (from === 'background') run(args('open', 'com.apple.springboard'), 'open');
  sim('terminate', phone, bundle);
  await fixture.stop();
  await open(bundle);
  await find('Chat info, ' + name, 'button');
  await find('Retry', 'button', true);
}

// wait for two matching frames. rows, menus and sheets can move while already visible.
async function stableTarget(label: string, matches: (node: Node, tree: Node[]) => boolean) {
  let last: string | undefined;
  let target: { node: Node, tree: Node[] } | undefined;
  await waitFor('stable ' + label, async () => {
    const tree = nodes();
    const node = tree.find(n => n.hittable && n.enabled !== false && matches(n, tree));
    const rect = node?.rect;
    const frame = rect && [rect.x, rect.y, rect.width, rect.height].join(',');
    const settled = frame && frame === last;
    last = frame;
    if (!node || !settled) return false;
    target = { node, tree };
    return true;
  });
  return target!;
}

async function copyFromMenu(label: string, action: string, offline = false) {
  const message = await stableTarget('message bubble', n => n.label?.includes(label) === true);
  drive('longpress', '@' + message.node.ref, '650', '--settle');
  const menu = await stableTarget(action + ' button', n => n.kind === 'button' && n.label === action);
  if (offline && menu.tree.some(n => n.kind === 'button' && ['Reply', 'Forward', 'Edit', 'Delete'].includes(n.label ?? '')))
    throw Error('online actions were available on a cached message');
  drive('press', '@' + menu.node.ref, '--settle');
  await waitFor('copy menu to dismiss', async () => {
    const tree = nodes();
    return tree.some(n => n.label?.startsWith('Chat info, ')) &&
      !tree.some(n => n.kind === 'button' && n.label === action);
  });
}

async function copyMessage(text: string, offline = false) {
  await copyFromMenu(text.split('\n')[0]!, 'Copy', offline);
  await waitFor('literal clipboard text', async () => sim('pbpaste', phone) === text);
}

// simctl pbpaste reads text. use the system paste control in a separate process to check an image.
async function installReceiver() {
  const dir = join(scratch, 'PasteCheck.app');
  const info = join(dir, 'Info.plist');
  mkdirSync(dir);
  await Bun.write(info, JSON.stringify({
    CFBundleIdentifier: receiver, CFBundleDisplayName: 'Paste Test', CFBundleExecutable: 'PasteCheck',
    CFBundlePackageType: 'APPL', CFBundleVersion: '1', CFBundleShortVersionString: '1',
    MinimumOSVersion: '17.0', UILaunchScreen: {},
    UIApplicationSceneManifest: { UIApplicationSupportsMultipleScenes: false, UISceneConfigurations: {} },
  }));
  run(['plutil', '-convert', 'xml1', info], 'test plist');
  const sdk = run(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], 'simulator sdk');
  run(['xcrun', '--sdk', 'iphonesimulator', 'swiftc', '-parse-as-library', '-sdk', sdk,
    '-target', 'arm64-apple-ios17.0-simulator', resolve(import.meta.dir, '../../apps/mux3/tests/PasteCheck.swift'),
    '-o', join(dir, 'PasteCheck')], 'build paste receiver');
  run(['codesign', '--force', '--sign', '-', dir], 'sign paste receiver');
  sim('install', phone, dir);
}

async function copyPhoto() {
  const caption = 'Meet at the terminal';
  await fixture.sendPhoto(Bun.file(join(app, 'Mux120.png')), caption);
  await copyFromMenu('View photo', 'Copy Caption');
  await waitFor('photo caption', async () => sim('pbpaste', phone) === caption);
  await copyFromMenu('View photo', 'Copy Photo');
  await waitFor('photo copy', async () => !nodes().some(n => n.label?.includes('Copying photo')));
  await open(receiver);
  await press('Paste', 'button', true);
  await find('PNG 120 by 120');
  await open(bundle);
  await find('Chat info, Ferry plans', 'button');
}

async function pasteInComposer() {
  const field = await find('Message', 'text-view', true);
  drive('longpress', '@' + field.ref, '700', '--settle');
  await waitFor('Paste in the edit menu', async () => {
    const paste = nodes().find(n => n.hittable && n.label === 'Paste' && (n.kind === 'menu-item' || n.kind === 'cell'));
    if (!paste) return false;
    drive('press', '@' + paste.ref, '--settle');
    return true;
  });
}

async function pasteAttachments() {
  const caption = 'The return crossing';
  const photo = 'm.image';
  const file = 'm.file';
  const imageCount = async () => (await fixture.messages()).filter(e => e.content.msgtype === photo).length;
  await installReceiver();
  await open(bundle);
  await signIn('test1');
  await openChat('Ferry plans');
  await find('Island trip note 52');
  await copyPhoto();
  const initial = await imageCount();
  await type('Message', caption);
  await waitFor('caption draft', async () => nodes().some(n => n.value === caption));
  await pasteInComposer();
  await find('Photo preview');
  await find('Send attachment');
  await waitFor('caption in the review', async () => nodes().some(n => n.value === caption));
  await press('Cancel', 'button', true);
  await waitFor('draft after cancelling paste', async () =>
    nodes().some(n => n.label === 'Message' && n.value === caption));
  if (await imageCount() !== initial) throw Error('cancelling a paste sent a photo');
  await pasteInComposer();
  await find('Photo preview');
  await press('Send', 'button', true);
  await waitFor('pasted photo delivered', async () => (await imageCount()) === initial + 1);
  const sentPhoto = (await fixture.messages()).find(e => e.content.msgtype === photo && e.content.body === caption)?.content;
  if (sentPhoto?.info?.mimetype !== 'image/jpeg' || !sentPhoto.url) throw Error('missing pasted photo or caption');
  const image = await fixture.attachment(sentPhoto.url);
  if (image[0] !== 0xff || image[1] !== 0xd8 || image.length !== sentPhoto.info.size) throw Error('unreadable uploaded image');
  await find('Voice message', 'button', true);
  await open(receiver);
  await press('Copy document', 'text', true);
  await open(bundle);
  await pasteInComposer();
  await find('Send attachment');
  await press('Send', 'button', true);
  await waitFor('pasted PDF delivered', async () => (await fixture.messages()).some(e => e.content.msgtype === file));
  const doc = (await fixture.messages()).find(e => e.content.msgtype === file)?.content;
  if (!doc?.url || doc.info?.mimetype !== 'application/pdf') throw Error('missing PDF upload');
  const pdf = await fixture.attachment(doc.url);
  if (new TextDecoder().decode(pdf.slice(0, 5)) !== '%PDF-' || pdf.length !== doc.info.size)
    throw Error('unreadable uploaded PDF');
  await find('Voice message', 'button', true);
  await open(receiver);
  await press('Copy link', 'text', true);
  await open(bundle);
  await pasteInComposer();
  await waitFor('URL inserted in editor', async () => nodes().some(n => n.label === 'Message' &&
    n.value === 'https://example.org/ferry'));
  await press('Send', 'button', true);
  await waitFor('pasted link', async () => (await fixture.messages()).some(e =>
    e.content.msgtype === 'm.text' && e.content.body === 'https://example.org/ferry'));
  await find('Voice message', 'button', true);
  await signOut();
  await waitFor('session revoked', async () => await fixture.sessionCount() === 2);
  console.log('Photo and PDF paste required review. Cancel kept the draft. The other account fetched both uploads and received a web link as text.');
}

async function openSettings() {
  await press('Inbox menu', inboxMenuRoles, true);
  const item = await stableTarget('Settings menu item', n => n.kind === 'button' && n.label === 'Settings');
  drive('press', '@' + item.node.ref, '--settle');
  await find('Settings', 'text', true);
}

async function signOut(checkCancellation = false) {
  await press('Back', 'button', true);
  await openSettings();
  await confirmSignOut(checkCancellation);
}

async function confirmSignOut(checkCancellation = false) {
  const title = 'Sign out of Mux?';
  async function choose(action: 'Cancel' | 'Sign out') {
    // on a compact phone the row starts below the visible part of the list.
    const isRow = (n: Node) => n.kind === 'button' && n.label === 'Sign out';
    if (!nodes().some(n => isRow(n) && n.hittable)) drive('gesture', 'pan', '180', '470', '0', '-255', '430');
    const row = await stableTarget('sign-out row', isRow);
    drive('press', '@' + row.node.ref, '--settle');
    // the settings row behind the alert can still be reported as hittable.
    await waitFor(action + ' in the sign-out alert', async () => {
      const tree = nodes();
      const start = tree.findIndex(n => n.label === title && (n.kind === 'group' || n.kind === 'alert'));
      const alert = tree[start];
      if (!alert) return false;
      for (const node of tree.slice(start + 1)) {
        if (node.depth <= alert.depth) break;
        if (node.kind !== 'button' || node.label !== action || !node.hittable) continue;
        drive('press', '@' + node.ref, '--settle');
        return true;
      }
      return false;
    });
  }
  if (checkCancellation) {
    const before = await fixture.sessionCount();
    await choose('Cancel');
    await waitFor('return to settings', async () => {
      const tree = nodes();
      return !tree.some(n => n.label === title) &&
        tree.some(n => n.kind === 'button' && n.label === 'Sign out' && n.hittable);
    });
    if (await fixture.sessionCount() !== before) throw Error('Cancel changed the server session');
  }
  await choose('Sign out');
  await find('Sign in with Matrix');
}

async function copyAccountID(expected: string, offline: boolean) {
  const { node, tree } = await stableTarget('Matrix ID', n => n.kind === 'button' && n.label === 'Copy Matrix ID');
  if (node.value !== expected || !node.rect || node.rect.height < 44) throw Error('inaccessible Matrix ID');
  const connectedOnly = ['Sign out', 'Send read receipts', 'Use names from Contacts', 'Restore message keys'];
  if (offline && tree.some(n => connectedOnly.includes(n.label ?? ''))) throw Error('online control in offline Settings');
  if (offline && !tree.some(n => n.label === 'Retry' && n.hittable && n.rect && n.rect.height >= 44))
    throw Error('missing full-size retry action in offline Settings');
  const reset = Bun.spawnSync(['xcrun', 'simctl', '--set', devices, 'pbcopy', phone], {
    env, stdin: Buffer.from('new copy required'),
  });
  if (reset.exitCode !== 0) throw Error('could not reset the simulator clipboard');
  drive('press', '@' + node.ref, '--settle');
  await waitFor('exact Matrix ID on clipboard', async () => sim('pbpaste', phone) === expected);
  await find('Copy Matrix ID', 'button', true);
}

async function searchHistory() {
  const draft = 'Keep my place at the dock';
  async function selectMatch(text: string, offline: boolean) {
    await press(offline ? 'Search chats' : 'Search messages', 'button', true);
    if (offline) await find('Searching chats saved on this device');
    await type(offline ? 'Chats and messages' : 'Search messages', text);
    await press('Photos', 'button', true);
    await find('No matches');
    await press('All', 'button', true);
    if (!offline) {
      const preview = (n: Node) => n.kind === 'text' && n.label === text && !!n.rect;
      const normal = await stableTarget('message preview', preview);
      const height = normal.node.rect!.height;
      sim('ui', phone, 'content_size', 'accessibility-extra-extra-extra-large');
      const enlarged = await stableTarget('large-text preview', n => preview(n) && n.rect!.height > height);
      const keyboard = enlarged.tree.find(n => n.kind === 'keyboard')?.rect;
      const message = enlarged.node.rect!;
      if (!keyboard || message.y + message.height > keyboard.y) throw Error('keyboard covered the search match');
      sim('ui', phone, 'content_size', 'large');
      await stableTarget('standard preview', n => preview(n) && n.rect!.height === height);
    }
    const match = await stableTarget('message result', n => n.kind === 'button' && !!n.label?.includes(text));
    for (const label of ['Clear search', 'All', 'Photos']) {
      const control = match.tree.find(n => n.kind === 'button' && n.label === label && n.hittable);
      if (!control?.rect || Math.min(control.rect.width, control.rect.height) < 44)
        throw Error('small or missing search control ' + label);
    }
    // a short preview leaves the row center between labels. the whole row should open.
    const box = match.node.rect;
    if (!box) throw Error('no message result frame');
    drive('press', String(Math.round(box.x + box.width / 2)), String(Math.round(box.y + box.height / 2)), '--settle');
    await find('Chat info, Ferry plans', 'button');
    const { tree } = await stableTarget('selected message', n => !!n.label?.includes(text));
    if (!tree.some(n => n.value === draft)) throw Error('draft changed during search');
    if (!tree.some(n => n.label === 'Latest messages' && n.hittable)) throw Error('did not jump back in history');
    await copyMessage(text, offline);
  }

  await open(bundle);
  await signIn('test1');
  await openChat('Ferry plans');
  await find('Island trip note 52');
  await type('Message', draft);
  await waitFor('draft before search', async () => nodes().some(n => n.value === draft));
  await selectMatch('Island trip note 35', false);
  console.log('The chat search returned to the selected message with the unsent draft intact.');
  await restartOffline('Ferry plans', 'background');
  await press('Back', 'button', true);
  await selectMatch('Island trip note 29', true);
  await fixture.start();
  await press('Retry', 'button', true);
  await find('Send', 'button', true);
  await waitFor('draft after reconnect', async () => nodes().some(n => n.value === draft));
  if ((await fixture.messages()).some(e => e.content.body === draft)) throw Error('the unsent draft reached the server');
  await signOut();
  await waitFor('session revoked', async () => await fixture.sessionCount() === 2);
  console.log('Offline inbox search opened the older message. Copy and reconnect preserved the unsent draft.');
}

async function accountSettings() {
  const id = await fixture.ownerID();
  await open(bundle);
  await signIn('test1');
  await openChat('Ferry plans');
  await find('Island trip note 52');
  await press('Back', 'button', true);
  await openSettings();
  await copyAccountID(id, false);
  const sessions = await fixture.sessionCount();
  run(args('open', 'com.apple.springboard'), 'open');
  sim('terminate', phone, bundle);
  await fixture.stop();
  const pid = await open(bundle);
  await find('Retry', 'button', true);
  await copyAccountID(id, true);
  await press('Back', 'button', true);
  await openSettings();
  await copyAccountID(id, true);
  await fixture.start();
  await press('Retry', 'button', true);
  await find('Send read receipts', undefined, true, 90_000);
  await copyAccountID(id, false);
  if (processId() !== pid || await fixture.sessionCount() !== sessions)
    throw Error('reconnecting in Settings restarted the app or changed the server session');
  await confirmSignOut();
  await waitFor('session revoked', async () => await fixture.sessionCount() === 2);
  await press('Explore sample inbox');
  await openSettings();
  await find('Leave sample inbox', 'button', true);
  if (nodes().some(n => n.label === 'Copy Matrix ID' || n.label?.includes(id) || n.value === id))
    throw Error('previous account in sample settings');
  console.log('Settings copied the exact ID online and offline. Retry kept the session. Sign-out cleared the account.');
}

async function interruptedScroll(pid: string) {
  await press('Explore sample inbox');
  await find('Maya Chen');
  const dragging = Bun.spawn(args('gesture', 'pan', '196', '723', '0', '-360', '2700', '--hold-ms', '120'),
    { env, stdout: 'ignore', stderr: 'ignore' });
  await Bun.sleep(1500);
  if (dragging.exitCode !== null) throw Error('drag ended before the interruption');
  sim('launch', phone, 'com.apple.Preferences');
  if (await dragging.exited !== 0) throw Error('drag failed during interruption');
  const resumed = launch(bundle);
  if (resumed !== pid) throw Error(`app restarted during drag (${pid} to ${resumed})`);
  let before: Node[] = [];
  await waitFor('resumed inbox', async () => {
    before = nodes();
    return before.some(n => n.label === 'Inbox menu') && before.filter(n => n.kind === 'button').length > 3;
  });
  drive('gesture', 'pan', '195', '721', '0', '-460', '550');
  const items = (list: Node[]) => list.filter(n => n.kind === 'button').map(n => n.label);
  const initial = items(before);
  if (initial.length < 3) throw Error('inbox was still loading after the interruption');
  await waitFor('scroll after interruption', async () => items(nodes()).some(item => !initial.includes(item)));
  sim('terminate', phone, bundle);
  await open(bundle);
  await find('Sign in with Matrix');
}

function processId(id = bundle) {
  const launch = sim('spawn', phone, 'launchctl', 'list').split('\n')
    .find(line => line.includes('UIKitApplication:' + id + '[') && /^\d+\s/.test(line));
  return launch?.split(/\s+/)[0];
}

async function visitSettings() {
  const settings = 'com.apple.Preferences';
  const original = processId();
  // only the button can launch settings in this disposable simulator.
  if (processId(settings)) sim('terminate', phone, settings);
  await press('Open Settings', 'button', true);
  await waitFor('iOS Settings opened', async () => !!processId(settings));
  if (await open(bundle) !== original) throw Error('Mux restarted while opening Settings');
}

async function setReminder(permission: 'allow' | 'deny') {
  for (const label of ['Chat info, Ferry plans', 'Remind me', 'Set reminder']) {
    const { node } = await stableTarget(label, n => n.kind === 'button' && n.label === label);
    drive('press', '@' + node.ref, '--settle');
  }
  const { node } = await stableTarget('notification permission prompt', n =>
    n.kind === 'button' && (permission === 'allow' ? n.label === 'Allow' : /^Don['’]t Allow$/.test(n.label ?? '')));
  drive('press', '@' + node.ref, '--settle');
}

async function permissions() {
  sim('privacy', phone, 'revoke', 'microphone', bundle);
  sim('privacy', phone, 'revoke', 'contacts', bundle);
  await open(bundle);
  await signIn('test1');
  await openChat('Ferry plans');
  await press('Voice message', 'button', true);
  await find('Allow microphone access');
  await find('Choose audio file', 'button');
  if (nodes().some(n => n.label === 'Record' && n.enabled !== false)) throw Error('microphone denial still offered Record');
  await visitSettings();
  await find('Allow microphone access');
  await press('Cancel', 'button', true);
  await setReminder('deny');
  await find('Reminder saved in Mux');
  await visitSettings();
  await press('Done', 'button', true);
  await press('Back', 'button', true);
  await find('Ferry plans, Reminder', 'button');
  await openSettings();
  await find('Allow contact access');
  await visitSettings();
  await find('Allow contact access');
  await press('Back', 'button', true);
  await openChat('Ferry plans');
  await signOut(true);
  await waitFor('session revoked', async () => await fixture.sessionCount() === 2);
  console.log('Denied access opened Settings. The chat and reminder survived. Cancel kept the session until sign-out.');
}

async function reminderTap(mode: 'cold' | 'warm' | 'draft') {
  const cold = mode === 'cold';
  run(args('open', 'com.apple.springboard'), 'open');
  sim('terminate', phone, bundle);
  const at = await fixture.moveReminder(mode === 'draft' ? 51 : 42);
  const marker = mode + ' session synchronized';
  await fixture.send(marker);
  const initial = await open(bundle);
  // a cached row can still show the old date. wait for the new sync before leaving the app.
  await waitFor('updated reminder and message', async () => {
    const tree = nodes();
    return tree.some(n => n.kind === 'button' && n.label?.includes('Ferry plans, Reminder') &&
      n.label.includes(marker)) &&
      !tree.some(n => n.label?.includes('Reconnecting') || n.label === 'Retry');
  });
  const draft = 'Draft in the other chat';
  if (mode === 'draft') {
    await openChat('Private ferry notes');
    await type('Message', draft);
    await waitFor('typed draft', async () => nodes().some(n => n.value === draft));
  } else {
    await openSettings();
    await find('Sign out', 'button');
  }
  run(args('open', 'com.apple.springboard'), 'open');
  if (cold) sim('terminate', phone, bundle);
  drive('press', '200', '430');
  const control = processId();
  if (cold ? !!control : control !== initial) throw Error('unexpected app process after the blank control tap');
  await Bun.sleep(Math.max(0, at - Date.now() - 3800));
  await waitFor('system notification banner', async () => {
    const banner = nodes().find(n => n.label?.includes('Reply reminder'));
    if (!banner) return false;
    if (banner.label?.match(/Ferry plans|Island trip|session synchronized/)) throw Error('chat details appeared in the banner');
    if (processId() !== control) throw Error('app restarted before the banner tap');
    drive('press', '@' + banner.ref);
    return true;
  }, 15_000);
  await waitFor('app opened by iOS', async () => !!processId(), 7000);
  const after = processId();
  if (cold ? after === initial : after !== initial) throw Error('unexpected process after the banner tap');
  if (await open(bundle) !== after) throw Error('the driver launched the app');
  await find('Chat info, Ferry plans', 'button');
  await find(marker);
  if (nodes().some(n => n.value === draft)) throw Error('another conversation’s draft followed the tap');
  await press('Back', 'button', true);
  // let the restored route finish closing before the next background and termination.
  await stableTarget('updated inbox after reminder', n => n.kind === 'button' &&
    n.label?.startsWith('Ferry plans') === true && n.label.includes(marker));
  if (mode === 'draft') {
    await openChat('Private ferry notes');
    await waitFor('draft in its original chat', async () => nodes().some(n => n.value === draft));
    console.log('The reminder switched chats and left the draft in its original conversation.');
  } else {
    console.log('One tap replaced Settings with the requested chat ' + (cold ? 'after termination.' : 'from suspension.'));
  }
}

async function reminders() {
  await open(bundle);
  await signIn('test1');
  await openChat('Ferry plans');
  await find('Island trip note 52');
  await setReminder('allow');
  await press('Done', 'button', true);
  await press('Back', 'button', true);
  await find('Ferry plans, Reminder', 'button');
  await reminderTap('cold');
  await reminderTap('warm');
  await fixture.encryptedChat();
  await reminderTap('draft');
  await signOut();
  await waitFor('session revoked', async () => await fixture.sessionCount() === 2);
}

// the old installation lives only on the disposable simulator. pass both secrets by pipe.
async function backupFromAnotherDevice(): Promise<string> {
  const binary = join(scratch, 'RecoverySeed');
  const sdk = run(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], 'simulator sdk');
  const minimum = run(['plutil', '-extract', 'MinimumOSVersion', 'raw', join(app, 'Info.plist')], 'simulator version');
  run([join(import.meta.dir, 'link-matrix.sh'), resolve(app, '../simulator'),
    resolve(import.meta.dir, '../../apps/multiplexer/modules/apple/MatrixSDKFFI.xcframework/ios-arm64-simulator'),
    '--sdk', 'iphonesimulator', 'swiftc', '-parse-as-library', '-swift-version', '5', '-sdk', sdk,
    '-target', 'arm64-apple-ios' + minimum + '-simulator',
    resolve(import.meta.dir, '../../apps/mux3/tests/RecoverySeed.swift'), '-o', binary], 'compile recovery test');
  const seed = Bun.spawnSync(['xcrun', 'simctl', '--set', devices, 'spawn', phone, binary], {
    env, stdin: Buffer.from(JSON.stringify(fixture.login('test1'))), timeout: 240_000,
  });
  if (seed.exitCode !== 0) {
    const step = seed.stderr.toString().match(/recovery setup failed during [a-z ]+/)?.[0];
    throw Error(step ?? 'recovery device failed (' + seed.exitCode + ')');
  }
  let key: unknown;
  try { key = JSON.parse(seed.stdout.toString()).key; }
  catch { throw Error('invalid recovery device response'); }
  if (typeof key !== 'string' || !key.trim()) throw Error('no recovery key');
  await waitFor('older device signed out', async () => await fixture.sessionCount() === 2);
  console.log('The old device backed up an encrypted message and signed out.');
  return key;
}

async function recover() {
  const key = await backupFromAnotherDevice();
  const original = 'Tickets are under the blue hat';
  await fixture.send('Did you see Earlier plans?');
  await open(bundle);
  await signIn('test1');
  await waitFor('another chat mentioning the target above its row', async () => {
    const rows = nodes().filter(n => n.kind === 'button' && n.hittable);
    const preview = rows.find(n => n.label?.startsWith('Ferry plans, ') && n.label.includes('Earlier plans'));
    const target = rows.find(n => n.label?.startsWith('Earlier plans, '));
    return !!preview?.rect && !!target?.rect && preview.rect.y < target.rect.y;
  });
  await openChat('Earlier plans');
  const locked = await find('Waiting for encryption keys', undefined, false, 90_000);
  if (nodes().some(n => n.label?.includes(original))) throw Error('message appeared before recovery');
  drive('longpress', '@' + locked.ref, '650', '--settle');
  const actions = ['Copy', 'Reply', 'React', 'Save message', 'Forward', 'Delete'];
  const tree = nodes();
  if (!tree.some(n => n.label?.includes('Waiting for encryption keys')) ||
      tree.some(n => n.kind === 'button' && actions.includes(n.label ?? '')))
    throw Error('locked placeholder offered message actions');
  await press('Back', 'button', true);
  await openSettings();
  await fillSecret('Recovery key', '   ');
  if (!nodes().some(n => n.label === 'Restore message keys' && n.enabled === false))
    throw Error('blank recovery key was accepted');
  await fillSecret('Recovery key', 'invalid test key');
  await press('Restore message keys');
  await find('That key doesn’t match this account');
  await fillSecret('Recovery key', key);
  await find('Restore message keys', 'button');
  drive('keyboard', 'return');
  await find('This iPhone can use your backup', undefined, false, 90_000);
  if (nodes().some(n => n.kind === 'securetextfield')) throw Error('key input remained after recovery');
  await press('Back', 'button', true);
  await openChat('Earlier plans');
  await find(original, undefined, false, 60_000);
  await restartOffline('Earlier plans', 'foreground');
  await copyMessage(original, true);
  await press('Back', 'button', true);
  await find('Inbox menu', inboxMenuRoles, true);
  sim('terminate', phone, bundle);
  await open(bundle);
  await find('Retry', 'button', true);
  await find('Inbox menu', inboxMenuRoles, true);
  await openChat('Earlier plans', 'offline');
  await find(original);
  console.log('Recovered text was available offline. Back kept the inbox open across another launch.');
  await fixture.start();
  await press('Retry', 'button', true);
  await find('Voice message', 'button', false, 90_000);
  await find(original);
  await signOut();
  await waitFor('session revoked', async () => await fixture.sessionCount() === 2);
  console.log('The fresh install rejected the wrong key and restored the encrypted message. Copy and sign-out passed.');
}

async function exercise() {
  if (run(['plutil', '-extract', 'CFBundleIdentifier', 'raw', join(app, 'Info.plist')], 'bundle id') !== bundle)
    throw Error('expected the dedicated development bundle');
  await fixture.boot();
  console.log('Loopback homeserver ready with 52 messages.');
  phone = sim('create', 'Mux QA', 'com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro');
  if (!/^[0-9A-F-]{36}$/i.test(phone)) throw Error('invalid simulator id');
  sim('bootstatus', phone, '-b');
  sim('install', phone, app);
  if (Bun.argv.includes('--search')) return searchHistory();
  if (Bun.argv.includes('--paste')) return pasteAttachments();
  if (Bun.argv.includes('--reminders')) return reminders();
  if (Bun.argv.includes('--permissions')) return permissions();
  if (Bun.argv.includes('--account')) return accountSettings();
  if (Bun.argv.includes('--recovery')) return recover();
  const copy = join(scratch, 'Peer.app');
  cpSync(app, copy, { recursive: true });
  run(['plutil', '-replace', 'CFBundleIdentifier', '-string', peer, join(copy, 'Info.plist')], 'peer id');
  run(['plutil', '-replace', 'CFBundleDisplayName', '-string', 'Test Peer', join(copy, 'Info.plist')], 'peer name');
  run(['codesign', '--force', '--sign', '-', copy], 'ad hoc sign');
  sim('install', phone, copy);
  await installReceiver();
  await interruptedScroll(await open(bundle));
  console.log('The first drag after returning moved the inbox in the same process.');
  await signIn('test1');
  await openChat('Ferry plans');
  await find('Island trip note 52');
  await copyPhoto();
  console.log('A second app received the photo through the system Paste control.');
  const meeting = 'Meet me by the lighthouse\nCafé "du port" · الميناء';
  await fixture.send(meeting);
  await copyMessage(meeting);
  console.log('Exact clipboard copied the complete multilingual message without leaving the thread.');
  await type('Message', 'See you at the pier');
  await press('Send', 'button', true);
  await waitFor('peer delivery', async () => (await fixture.messages()).some(e => e.content.body === 'See you at the pier'));
  await find('Voice message', 'button');
  drive('type', 'A draft to keep');
  await waitFor('saved draft text', async () => nodes().some(n => n.value === 'A draft to keep'));
  await Bun.sleep(1100);
  await restartOffline('Ferry plans', 'background');
  await find('Meet me by the lighthouse');
  await waitFor('offline draft', async () => nodes().some(n => n.value === 'A draft to keep'));
  await copyMessage('See you at the pier', true);
  console.log('Offline copy worked with network actions hidden.');
  if (nodes().some(n => n.kind === 'button' && n.label === 'Send' && n.enabled !== false))
    throw Error('send was available in a cached conversation');
  await fixture.start();
  await press('Retry', 'button', true);
  await find('Send', 'button', true);
  await waitFor('restored draft', async () => nodes().some(n => n.value === 'A draft to keep'));
  await press('Back', 'button', true);
  console.log('Two-way delivery, cold offline history, draft restoration and reconnect passed.');

  await fixture.encryptedChat();
  await open(peer);
  await signIn('test2');
  await openChat('Private ferry notes');
  await find('Message', 'text-view');
  await open(bundle);
  await openChat('Private ferry notes');
  await waitFor('encryption ready', async () => nodes().some(n => n.label === 'No messages yet'));
  await type('Message', 'The lighthouse is in view');
  await press('Send', 'button', true);
  await waitFor('encrypted payload', async () => (await fixture.messages(true)).some(e =>
    e.type === 'm.room.encrypted' && e.content.algorithm === 'm.megolm.v1.aes-sha2' &&
    !!e.content.ciphertext && !e.content.body));
  await open(peer);
  await find('The lighthouse is in view');
  await type('Message', 'I see the ferry too');
  await press('Send', 'button', true);
  await waitFor('encrypted answer', async () => {
    const stored = (await fixture.messages(true)).filter(e => e.type === 'm.room.encrypted');
    if (stored.length < 2) return false;
    if (stored.some(e => e.content.algorithm !== 'm.megolm.v1.aes-sha2' ||
      !e.content.ciphertext || e.content.body)) throw Error('unexpected encrypted event');
    const events = JSON.stringify(await fixture.messages(true));
    if (events.includes('The lighthouse is in view') || events.includes('I see the ferry too'))
      throw Error('plaintext in the private room');
    return true;
  });
  await open(bundle);
  await find('I see the ferry too');
  console.log('Two Mux installs exchanged encrypted messages. The server stored only ciphertext.');
  await signOut();
  await open(peer);
  await signOut();
  await waitFor('both sessions revoked', async () => await fixture.sessionCount() === 2);
  console.log('Both clients signed out. Only the two seed sessions remain.');
}

let stopping = false;
async function cleanup() {
  if (stopping) return;
  stopping = true;
  try {
    if (/^[0-9A-F-]{36}$/i.test(phone)) {
      run(args('close'), 'close', true);
      run([...driver, 'daemon', 'stop', '--clean', '--state-dir', state], 'stop driver', true);
      run(['xcrun', 'simctl', '--set', devices, 'shutdown', phone], 'shutdown', true);
      sim('delete', phone);
    }
  } finally {
    await fixture.stop();
  }
  rmSync(state, { recursive: true, force: true });
  rmSync(scratch, { recursive: true, force: true });
}

for (const signal of ['SIGINT', 'SIGTERM'] as const) process.once(signal, async () => {
  await cleanup();
  process.exit(130);
});
try { await exercise(); }
finally { await cleanup(); }
