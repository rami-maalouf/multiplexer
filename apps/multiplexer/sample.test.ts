import { expect, test } from 'bun:test';
import { sampleInbox } from './sample.ts';

test('sample fixtures are inactive outside a visit and independent of previous visits', () => {
  expect(sampleInbox(false, 0)).toEqual({ rooms: [], messages: [] });
  const first = sampleInbox(true, 0);
  first.rooms[0].name = 'changed';
  first.messages[0].body = 'changed';
  const second = sampleInbox(true, 0);
  expect(second.rooms[0].name).toBe('Maya Chen');
  expect(second.messages[0].body).toBe('How was the ride over?');
});

test('all sample previews and pin targets belong to a fictional conversation', () => {
  const now = Date.now();
  const { rooms, messages } = sampleInbox(true, now);
  const ids = rooms.map(r => r.id);
  expect(ids).toContain('maya');
  expect(ids).toContain('studio');
  expect(ids).toContain('leo');
  expect(new Set(ids).size).toBe(rooms.length);
  expect(new Set(messages.map(m => m.id)).size).toBe(messages.length);
  for (const r of rooms) {
    expect(r.id).toMatch(/^[a-z]+$/);
    const lines = messages.filter(m => m.room === r.id);
    expect(lines.length).toBeGreaterThan(1);
    expect(lines.at(-1)).toMatchObject({ body: r.lastMessage, own: r.lastIsOwn, time: r.lastTime });
    expect(r.lastTime).toBeLessThan(now);
  }
});
