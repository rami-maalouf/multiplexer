// run against a dedicated, signed-out iphone simulator with the preview already open.
const udid = Bun.argv[2];
if (!udid) throw Error('usage: bun scripts/exact3/smoke.ts <simulator-udid>');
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
    if (ready(flatten(JSON.parse(axe('describe-ui'))))) return;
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
tap('Explore sample inbox');
tap('Maya Chen, unread');
tap('2 Replies');
await waitFor('focused replies', has('Close replies'));
axe('tap', '--id', 'mux-composer', '--wait-timeout', '4');
const body = 'I can bring the little camera and we can take the long way around the island after dinner. Does that work for you?';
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
  !has('Choose audio file')(items) && has('Search messages')(items) && receiptVisible(items));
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
  const bar = items.find(item => item.AXLabel === 'Search messages');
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
