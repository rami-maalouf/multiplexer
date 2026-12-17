import { expect, mock, test } from 'bun:test';
import type { Result, Write } from './app.contract.d.ts';

mock.module('@exact/clipboard', () => ({ ClipboardItem: class {}, write: async () => {} }));
mock.module('@exact/notifications', () => ({
  clearAppBadge: async () => {}, closeNotification: async () => {}, notificationStatus: async () => ({}),
  setAppBadge: async () => {}, showNotification: async () => {},
}));
const { overlay } = await import('./app.ts');
const args = ['room', true, 'Test room', 0, 'matrix', 'thread'] as const;
const empty: Result<'loadMessages'> = {
  room: 'room', atStart: true, group: false, firstUnread: '', openAtUnread: false, settling: false, cached: false, messages: [],
};
const send = (token: string, body = 'Same text', room = 'room', replyTo = ''): Write => ({
  id: Number(token.slice(-1)), mutation: 'sent', source: 'sendMessage',
  args: [room, body, replyTo, token, '@test:example.org', 1000], answered: false, keep() {},
});
const project = (base: Result<'loadMessages'>, writes: Write[]) => overlay('loadMessages', [...args], base, writes) ?? base;

test('send makes room immediately and identical sends have separate row identities', () => {
  const thread = project(empty, [send('send-1'), send('send-2')]);
  expect(thread.messages.map(m => m.presentationId)).toEqual(['send-1', 'send-2']);
  expect(thread.messages.map(m => m.body)).toEqual(['Same text', 'Same text']);
  expect(thread.messages[0].endsRun).toBe(false);
  expect(thread.messages[0].status).toBe('');
  expect(thread.messages[1].startsGroup).toBe(false);
  expect(thread.messages[1].state).toBe('sending');
  expect(thread.messages[1].status).toBe('Sending…');
  expect(thread.messages[1].ticks).toBe(0);
  expect(empty.messages).toEqual([]);
});

test('a native echo arriving before the send reply replaces only its matching presentation', () => {
  const writes = [send('send-1'), send('send-2')];
  const pending = project(empty, writes);
  const echo = { ...pending.messages[0], id: 'native-91', event: '$event', state: 'sent' };
  const thread = project({ ...empty, messages: [echo] }, writes);
  expect(thread.messages.map(m => m.id)).toEqual(['native-91', 'send-2']);
  expect(thread.messages.map(m => m.presentationId)).toEqual(['send-1', 'send-2']);
  expect(thread.messages[0].event).toBe('$event');
});

test('a successful enqueue remains visible until its echo is in the read answer', () => {
  const keep = mock(() => {});
  const queued = { ...send('send-1'), answered: true, reply: { ok: true, id: 'native-91', room: 'room' }, keep } as Write;
  const pending = project(empty, [queued]);
  expect(pending.messages).toHaveLength(1);
  expect(keep).toHaveBeenCalledTimes(1);
  const echo = { ...pending.messages[0], id: 'native-91' };
  expect(project({ ...empty, messages: [echo] }, [queued]).messages).toEqual([echo]);
  expect(keep).toHaveBeenCalledTimes(1);
});

test('a refused enqueue removes its placeholder and never alters another room', () => {
  const refused = { ...send('send-1'), answered: true } as Write;
  expect(project(empty, [refused]).messages).toEqual([]);
  expect(project(empty, [send('send-1', 'Same text', 'another-room')])).toBe(empty);
});

const recording = {
  recording: 'take', path: 'app:/tmp/note.ogg', duration: 7450, seconds: 7, size: 42000, waveform: [0.2, 1, 0.4], bars: [],
};
const voice = (token: string, replyTo = ''): Write => ({
  id: 3, mutation: 'sentVoice', source: 'sendVoice',
  args: ['room', recording, replyTo, token, '@test:example.org', 1010],
  answered: false, keep() {},
});

test('a voice reply quotes the selected message without adding a caption', () => {
  const first = { ...project(empty, [send('send-1')]).messages[0], id: '1', event: 'event-1', state: 'sent' };
  const { messages } = project({ ...empty, messages: [first] }, [voice('voice-2', '1')]);
  expect(messages[1]).toMatchObject({ isAudio: true, body: '', hasReply: true, replyEvent: 'event-1', replyBody: first.body });
});

test('a text reply can show its voice quote before the remote event arrives', () => {
  const note = { ...project(empty, [voice('voice-1')]).messages[0], id: '1', event: 'event-1', state: 'sent' };
  const reply = send('send-2', 'Good idea', 'room', '1');
  const { messages } = project({ ...empty, messages: [note] }, [reply]);
  expect(messages[1]).toMatchObject({ hasReply: true, replyEvent: 'event-1', replyBody: 'Voice message' });
});

test('voice enqueue passes the prepared file and presentation id to the native queue', async () => {
  const { answer } = await import('./app.ts');
  const later = mock(async (_request: unknown) => ({ ok: true }));
  const request = voice('voice-1', 'quoted');
  if (request.source !== 'sendVoice') throw new Error('expected a voice write');
  await answer('sendVoice', request.args, {} as never, {} as never, { available: true, later } as never);
  expect(later.mock.calls).toEqual([[{
    op: 'sendVoice', roomId: 'room', path: recording.path, duration: recording.duration, size: recording.size,
    waveform: recording.waveform, replyTo: 'quoted', presentationId: 'voice-1',
  }]]);
});

test('an outgoing voice note uses the prepared waveform and reconciles independently of text', () => {
  const writes = [send('send-1'), voice('voice-2')];
  const pending = project(empty, writes);
  expect(pending.messages.map(m => m.presentationId)).toEqual(['send-1', 'voice-2']);
  const note = pending.messages[1];
  expect(note.isAudio).toBe(true);
  expect(note.seconds).toBe(7);
  expect(note.bars).toHaveLength(32);
  expect(note.bars.map(b => b.level)).toContain(1);
  expect(note.body).toBe('');
  const echo = { ...note, id: 'native-2', event: 'event-2', state: 'sent' };
  expect(project({ ...pending, messages: [pending.messages[0], echo] }, writes).messages).toEqual([pending.messages[0], echo]);
  expect(project(empty, [{ ...voice('voice-3'), answered: true } as Write]).messages).toEqual([]);
});

test('the last confirmed receipt stays on its own message during a new send', () => {
  const old = { ...project(empty, [send('send-1')]).messages[0], id: 'old', state: 'sent', status: 'Delivered', ticks: 2 };
  const thread = project({ ...empty, messages: [old] }, [voice('voice-2'), send('send-3')]);
  expect(thread.messages.map(m => m.status)).toEqual(['Delivered', '', 'Sending…']);
  expect(thread.messages.map(m => m.ticks)).toEqual([2, 0, 0]);
});
