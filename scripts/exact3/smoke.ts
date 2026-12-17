// run against a dedicated, signed-out iphone simulator with the preview already open.
const udid = Bun.argv[2];
const variant = Bun.argv[3] ?? 'preview';
const burst = Bun.argv[4] === '--burst';
if (!udid || !['preview', 'original'].includes(variant) || (burst && variant !== 'original')) {
  throw Error('usage: bun scripts/exact3/smoke.ts <simulator-udid> [preview|original [--burst]]');
}
const axe = (...args: string[]) => {
  const run = Bun.spawnSync([process.env.AXE ?? 'axe', ...args, '--udid', udid]);
  if (run.exitCode !== 0) throw Error(run.stderr.toString() || 'simulator interaction failed');
  return run.stdout.toString();
};
type Element = {
  role: string;
  AXLabel: string | null;
  AXValue: string | null;
  AXUniqueId: string | null;
  frame: { x: number; width: number; y: number; height: number };
  children?: Element[];
};
function flatten(items: Element[]): Element[] {
  return items.flatMap(item => [item, ...flatten(item.children ?? [])]);
}
async function waitFor(description: string, ready: (items: Element[]) => boolean) {
  const deadline = Date.now() + 8000;
  do {
    const items = flatten(JSON.parse(axe('describe-ui')));
    if (ready(items)) return items;
    await Bun.sleep(200);
  } while (Date.now() < deadline);
  throw Error('Timed out waiting for ' + description);
}
const tap = (label: string) => axe('tap', '--label', label, '--wait-timeout', '5');
const has = (label: string) => (items: Element[]) => items.some(item => item.AXLabel === label);
const editor = (items: Element[]) => items.find(item => item.AXUniqueId === 'mux-composer');
function receiptVisible(items: Element[]) {
  const label = items.find(item => item.AXLabel === 'Delivered');
  const button = items.find(item => item.AXLabel === 'Attach');
  return !!label && !!button && label.frame.y > 0 && label.frame.y + label.frame.height <= button.frame.y - 7;
}

// refuse to enter a transcript unless this run entered the built-in fixture from the welcome screen.
const body = 'I can bring the little camera and we can take the long way around the island after dinner. Does that work for you?';
if (variant === 'original') {
  // relaunch can restore the last sample screen. leave only a recognized
  // fixture, then require the signed-out entry point on every run.
  const room = (items: Element[]) => items.some(item =>
    item.AXUniqueId === 'sample-composer' && item.AXLabel === 'Sample reply');
  const inbox = (items: Element[]) => items.some(item => item.AXUniqueId === 'leave-sample');
  const start = await waitFor('welcome or a restored sample screen', items =>
    has('Explore sample inbox')(items) || room(items) || inbox(items));
  if (room(start)) {
    axe('tap', '--id', 'back', '--wait-timeout', '5');
    await waitFor('the restored sample inbox', inbox);
    await Bun.sleep(500);
  }
  if (room(start) || inbox(start)) {
    axe('tap', '--id', 'leave-sample', '--wait-timeout', '5');
  }
}
await waitFor('the signed-out welcome screen', has('Explore sample inbox'));
tap('Explore sample inbox');
await waitFor('the offline inbox', has('Sample Inbox'));
tap('Maya Chen, unread');
if (variant === 'original') {
  const field = (items: Element[]) => items.find(item => item.AXUniqueId === 'sample-composer');
  await waitFor('the original sample composer', items => !!field(items));
  await Bun.sleep(500);
  axe('tap', '--id', 'sample-composer', '--wait-timeout', '4');
  // axe sends a key every 6 ms. keep the unpaced case as a separate input stress test.
  if (burst) {
    axe('type', body);
  } else {
    for (let i = 0; i < body.length; i += 6) {
      axe('type', body.slice(i, i + 6));
      await Bun.sleep(150);
    }
  }
  await waitFor('a growing multiline composer', items => {
    const draft = field(items);
    return draft?.AXValue === body && draft.frame.height > 56;
  });
  axe('tap', '--id', 'sample-send');
  await waitFor('the sent bubble above the cleared composer', items => {
    const sent = items.find(item => item.AXLabel === body);
    const input = field(items);
    return !!sent && !!input && !input.AXValue && sent.frame.y + sent.frame.height <= input.frame.y;
  });
  console.log('passed original launch, sample inbox, multiline input and send');
  process.exit(0);
}
tap('2 Replies');
await waitFor('focused replies', has('Close replies'));
axe('tap', '--id', 'mux-composer', '--wait-timeout', '4');
axe('type', body);
await waitFor('the entire draft', items => editor(items)?.AXValue === body);
tap('Send');
await waitFor('a multiline reply and its receipt above the keyboard', items =>
  has(body)(items) && !has('Send')(items) && receiptVisible(items));
// accessibility can expose the destination before the transition finishes.
await Bun.sleep(500);
tap('Close replies');
await waitFor('the third reply in the conversation', items => has('3 Replies')(items) && receiptVisible(items));
await Bun.sleep(500);
await waitFor('the settled receipt in the conversation', receiptVisible);
tap('Voice message');
await waitFor('the voice review controls', has('Choose audio file'));
await Bun.sleep(500);
tap('Cancel');
await waitFor('the restored conversation', items =>
  !has('Choose audio file')(items) && has('More')(items) && receiptVisible(items));
// the same text labels the original and two references. use the most recent reference button.
const original = 'That sounds great. Want to bring dinner?';
const reference = flatten(JSON.parse(axe('describe-ui'))).findLast(item =>
  item.role === 'AXButton' && item.AXLabel === original);
if (!reference) throw Error('Missing reply reference');
const { x, y, width, height } = reference.frame;
axe('tap', '-x', String(x + width / 2), '-y', String(y + height / 2));
await waitFor('the exchange opened from its reference', has('Close replies'));
axe('tap', '--id', 'mux-composer');
await Bun.sleep(600);
await waitFor('the receipt in the reopened exchange', receiptVisible);
tap(original);
const originalVisible = (items: Element[]) => {
  const row = items.find(item => item.role === 'AXStaticText' && item.AXLabel === original);
  const bar = items.find(item => item.AXLabel === 'More');
  const field = editor(items);
  return !!row && !!bar && !!field && row.frame.y >= bar.frame.y + bar.frame.height &&
    row.frame.y + row.frame.height < field.frame.y;
};
await Bun.sleep(500);
await waitFor('the original above the keyboard', originalVisible);
axe('tap', '--id', 'mux-composer');
const followup = 'See you there!';
axe('type', followup);
await waitFor('the follow-up draft', items => editor(items)?.AXValue === followup);
tap('Send');
await Bun.sleep(650);
await waitFor('the new delivery label after jumping back', items =>
  has(followup)(items) && !has('Latest messages')(items) && receiptVisible(items));
console.log('passed sample inbox, focused and main sends, receipt placement, voice cancellation and reference jump');
