// launch the dedicated simulator fixture before each run. the app name and seed
// are checked before we tap, type or send anything.
const [udid, mode] = Bun.argv.slice(2);
if (!udid || (mode && mode !== '--burst')) throw Error('usage: bun scripts/exact3/offline/smoke.ts <simulator-udid> [--burst]');
type Item = {
  AXUniqueId: string | null;
  AXLabel: string | null;
  AXValue: string | null;
  role: string;
  enabled: boolean;
  frame: { x: number; width: number; y: number; height: number };
  children?: Item[];
};
function axe(...args: string[]) {
  const run = Bun.spawnSync([process.env.AXE ?? 'axe', ...args, '--udid', udid]);
  if (run.exitCode !== 0) throw Error(run.stderr.toString());
  return run.stdout.toString();
}
function peer(event: 'read' | 'typing' | 'receive') {
  const run = Bun.spawnSync(['xcrun', 'simctl', 'notify_post', udid, 'org.exact.skeleton.mux-offline.' + event]);
  if (run.exitCode !== 0) throw Error(run.stderr.toString());
}
const flatten = (items: Item[]): Item[] => items.flatMap(item => [item, ...flatten(item.children ?? [])]);
const tap = (id: string) => axe('tap', '--id', id, '--wait-timeout', '4');
let items: Item[] = [];
const id = (name: string) => items.find(x => x.AXUniqueId === name);
const label = (name: string) => items.find(x => x.AXLabel === name);
const above = (a?: Item, b?: Item) => !!a && !!b && a.frame.y > 0 && a.frame.y + a.frame.height <= b.frame.y + 1;
function snapshot() {
  items = flatten(JSON.parse(axe('describe-ui')));
  if (items.find(x => x.role === 'AXApplication')?.AXLabel !== 'Mux Offline') {
    throw Error('expected the isolated Mux Offline simulator app');
  }
}

async function wait(description: string, ready: () => boolean) {
  const deadline = Date.now() + 10000;
  do {
    snapshot();
    if (ready()) {
      console.log('passed ' + description);
      return;
    }
    await Bun.sleep(180);
  } while (Date.now() < deadline);
  throw Error('timed out waiting for ' + description + ', editor length ' + (id('composer')?.AXValue?.length ?? 0));
}

// after a jump, axe can hit-test a message visible behind the glass. retry
// only when no input went out and a fresh snapshot confirms the overlap.
function tapSend(body: string) {
  try { tap('send'); }
  catch (error) {
    const overlap = String(error).match(/Another element, StaticText '(.*)', is at the matched element's tap point, so no input was sent\./);
    if (!overlap) throw error;
    snapshot();
    const button = id('send');
    if (!button?.enabled || button.role !== 'AXButton' || button.AXLabel !== 'Send' ||
        id('composer')?.AXValue !== body) throw error;
    const { x, y, width, height } = button.frame;
    const cx = x + width / 2, cy = y + height / 2;
    const contains = (item?: Item) => item && cx > item.frame.x && cx < item.frame.x + item.frame.width &&
      cy > item.frame.y && cy < item.frame.y + item.frame.height;
    if (!contains(id('composer-glass')) || !contains(id('composer-bar')) ||
        !items.some(x => x.role === 'AXStaticText' && x.AXLabel === overlap[1] && contains(x))) throw error;
    axe('tap', '-x', String(cx), '-y', String(cy));
  }
}

function landed(body: string, focused: boolean) {
  const bubble = label(focused ? 'Show in chat: ' + body : body);
  const receipt = label('Delivered');
  const input = id('composer');
  return !!id('cancel-reply') === focused && !input?.AXValue && above(bubble, receipt) && above(receipt, input);
}

async function acknowledge(body: string) {
  peer('read');
  await wait('read receipt on the newest message', () => items.some(x => x.AXLabel?.startsWith('Read ') &&
    above(label(body), x) && above(x, id('composer'))) && !label('Delivered'));
}

const draft = 'I can bring the little camera and we can take the long way around the island after dinner. Does that work for you?';
const lostKeyboard: string[] = [];
async function send(body: string, focused: boolean) {
  const where = focused ? 'focused chat' : 'main chat';
  if (!id('inputView')) {
    tap('composer');
    await Bun.sleep(550);
  }
  const stride = mode === '--burst' ? body.length : 6;
  for (let i = 0; i < body.length; i += stride) {
    axe('type', body.slice(i, i + stride));
    if (mode !== '--burst') await Bun.sleep(150);
  }
  await wait(where + ' draft', () => id('composer')?.AXValue === body && !!id('send') &&
    (body !== draft || id('composer')!.frame.height > 56));
  if (!id('inputView')) throw Error('enable the simulator software keyboard before testing ' + where);
  tapSend(body);
  await wait(where + ' delivery', () => landed(body, focused));
  // check once more after the handoff from the temporary bubble to the list.
  await Bun.sleep(550);
  await wait(where + ' settled receipt', () => landed(body, focused));
  if (!id('inputView')) lostKeyboard.push(where);
}

// exact can restore the last open room on relaunch. the in-memory timeline
// always starts fresh, so enter it through the inbox only if needed.
await wait('offline fixture', () => !!label('Maya Chen'));
if (!id('chat-title')) axe('tap', '--label', 'Maya Chen');
await wait('separate read and delivery labels', () => {
  const read = items.find(x => x.AXLabel?.startsWith('Read '));
  return above(id('bubble-old13'), read) && above(read, id('bubble-old14')) &&
    landed('See you soon!', false) && id('replies-old8')?.AXLabel === '2 Replies';
});
tap('replies-old8');
await wait('focused replies', () => !!id('cancel-reply') && !!id('show-in-chat-old8'));
// the fixture starts a few minutes ago. a boot-relative date here would
// insert a transient day header as soon as the first pending message lands.
await wait('recent date on the original', () => /^(Today|Yesterday)\b/.test(id('reply-time-old8')?.AXLabel ?? ''));
await send(draft, true);
tap('cancel-reply');
const quote = () => items.find(x => x.AXUniqueId?.startsWith('quote-send-') && x.AXLabel === 'Show replies: Around ten?');
await wait('reply in main chat', () => landed(draft, false) && !!quote());
tap(quote()!.AXUniqueId!);
await wait('focused chat reopened from its reference', () => landed(draft, true) && !!id('show-in-chat-old8'));
await acknowledge('Show in chat: ' + draft);
tap('show-in-chat-old8');
await wait('original in view', () => !id('cancel-reply') && above(id('chat-name'), id('bubble-old8')) &&
  above(id('bubble-old8'), id('composer')));

const followup = 'See you by the lake!';
await send(followup, false);
await acknowledge(followup);
peer('typing');
await wait('typing indicator', () => above(id('typing-bubble'), id('composer')));
peer('receive');
await wait('incoming message replaces typing', () => !id('typing-bubble') &&
  above(label('See you there!'), id('composer')));
if (lostKeyboard.length) throw Error('keyboard dismissed on send in ' + lostKeyboard.join(', '));
