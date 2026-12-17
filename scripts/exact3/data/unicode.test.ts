import { expect, test } from 'bun:test';
import { readFileSync } from 'node:fs';
import { expandEmojiProperties } from './unicode';

test('ibex can load the emoji pattern without changing flags, clusters or text presentation', () => {
  const source = readFileSync(new URL('../../../apps/multiplexer/app.ts', import.meta.url), 'utf8');
  const input = source.match(/^const EMOJI = \/(.*)\/gu;$/m)![1];
  const expanded = expandEmojiProperties(input);
  expect(expanded).not.toContain('\\p{');
  const before = new RegExp(input, 'gu');
  const after = new RegExp(expanded, 'gu');
  for (const text of [
    '\u{1F1E8}\u{1F1E6}', '\u{1F469}\u{1F3FD}\u200D\u{1F4BB}', '1\uFE0F\u20E3',
    '\u00A9', '\u00A9\uFE0F', 'hello', '123', '\u{1F602} test \u{1F61A}',
  ]) {
    expect(text.match(after)).toEqual(text.match(before));
  }
});
