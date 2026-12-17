import { expect, mock, test } from 'bun:test';

mock.module('@exact/clipboard', () => ({ ClipboardItem: class {}, write: async () => {} }));
mock.module('@exact/notifications', () => ({
  clearAppBadge: async () => {}, closeNotification: async () => {}, notificationStatus: async () => ({}),
  setAppBadge: async () => {}, showNotification: async () => {},
}));
const { statusOf } = await import('./app.ts');
const own = { isOwn: true, state: 'sent', readers: [] as { name: string; time: number }[], isDelivered: false };
const ana = { name: 'Ana', time: 2000 }, ben = { name: 'Ben', time: 3000 };

test('an own message is sent until its delivery or a reader is known', () => {
  expect(statusOf(own, false)).toEqual({ status: 'Sent', statusTime: 0, ticks: 1 });
  expect(statusOf({ ...own, isDelivered: undefined }, false)).toEqual({ status: 'Sent', statusTime: 0, ticks: 1 });
});

test('a delivery report advances the receipt to delivered', () => {
  expect(statusOf({ ...own, isDelivered: true }, false)).toEqual({ status: 'Delivered', statusTime: 0, ticks: 2 });
  expect(statusOf({ ...own, isDelivered: true }, true)).toEqual({ status: 'Delivered', statusTime: 0, ticks: 2 });
});

test('a read own message is seen, delivered or not', () => {
  expect(statusOf({ ...own, readers: [ana] }, false)).toEqual({ status: 'Seen', statusTime: 2000, ticks: 3 });
  expect(statusOf({ ...own, isDelivered: true, readers: [ana, ben] }, false)).toEqual({ status: 'Seen', statusTime: 3000, ticks: 3 });
  expect(statusOf({ ...own, readers: [ana, ben] }, true)).toEqual({ status: 'Seen by Ana and Ben', statusTime: 0, ticks: 3 });
});

test('an own pending message says sending with no receipt, even if delivery metadata is present', () => {
  expect(statusOf({ ...own, state: 'sending', isDelivered: true }, false)).toEqual({ status: 'Sending…', statusTime: 0, ticks: 0 });
});

test('a failed message leaves the status line empty for the retry controls', () => {
  expect(statusOf({ ...own, state: 'failed' }, false)).toEqual({ status: '', statusTime: 0, ticks: 0 });
});

test("another person's message never has an outgoing receipt", () => {
  expect(statusOf({ ...own, isOwn: false, isDelivered: true }, false)).toEqual({ status: '', statusTime: 0, ticks: 0 });
  expect(statusOf({ ...own, isOwn: false, readers: [ana] }, true)).toEqual({ status: 'Seen by Ana', statusTime: 0, ticks: 0 });
});

test('a direct reply keeps the outgoing marker and a fast acknowledgement transfers it once', async () => {
  const { answer } = await import('./app.ts');
  const raw = (id: string, isOwn: boolean) => ({
    ...own, id, event: id, sender: isOwn ? 'me' : 'other', senderName: 'Name', isOwn, time: 4000,
    body: 'Message', audio: {}, video: {}, file: {}, reply: {},
  });
  const first = { ...raw('first', true), isDelivered: true };
  const second = { ...raw('second', true), state: 'sending', event: '' };
  const messages = [first, raw('reply', false)];
  const native = { available: true, watch: () => {}, later: async () => ({ atStart: true, settling: false, firstUnread: '', messages }) };
  const statuses = async () => (await answer('loadMessages', ['markers', true, 'Name', 0, 'signal', 'thread'],
    {} as never, {} as never, native as never)).messages.map(m => m.status);
  expect(await statuses()).toEqual(['Delivered', '']);
  messages.push(second);
  expect(await statuses()).toEqual(['Delivered', '', 'Sending…']);
  second.state = 'failed';
  expect(await statuses()).toEqual(['Delivered', '', '']);
  second.state = 'sent';
  second.event = 'second';
  expect(await statuses()).toEqual(['', '', 'Sent']);
  messages.push(raw('next', false));
  expect(await statuses()).toEqual(['', '', 'Sent', '']);
});

test('leaving the foreground stops the typing listener without sending a typing notice', async () => {
  const { answer } = await import('./app.ts');
  const watch = mock((_key: string) => {});
  const later = mock(async ({ roomId }: { op: string; roomId: string }) => ({ room: roomId, active: roomId !== '' }));
  const load = (room: string) => answer('loadTyping', [room], {} as never, {} as never, { available: true, watch, later } as never);
  expect(await load('room')).toEqual({ room: 'room', active: true });
  expect(await load('')).toEqual({ room: '', active: false });
  expect(watch.mock.calls).toEqual([['typing']]);
  expect(later.mock.calls).toEqual([[{ op: 'typing', roomId: 'room' }], [{ op: 'typing', roomId: '' }]]);
});
