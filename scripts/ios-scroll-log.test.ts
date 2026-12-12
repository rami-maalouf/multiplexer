import { expect, test } from 'bun:test';
import { scrollLogBundle } from './ios-scroll-log.ts';

const original = { name: 'Mux', bundleVersion: '13', bundleIdentifier: 'com.example.mux' };
const signed = { name: 'Mux', bundleVersion: '15', bundleIdentifier: 'com.example.mux.signed' };

test('selects the requested installed build even when the original bundle is still present', () => {
  expect(scrollLogBundle([original, signed], '15')).toBe(signed.bundleIdentifier);
  expect(scrollLogBundle([signed, original], '13')).toBe(original.bundleIdentifier);
});

test('does not guess when the requested build is absent or ambiguous', () => {
  expect(() => scrollLogBundle([original], '15')).toThrow();
  expect(() => scrollLogBundle([{ ...signed, name: 'Drag Lab' }], '15')).toThrow();
  expect(() => scrollLogBundle([signed, { ...original, bundleVersion: '15' }], '15')).toThrow();
  expect(() => scrollLogBundle([{ ...signed, bundleIdentifier: '' }], '15')).toThrow();
});

test('an explicit identifier disambiguates two copies without bypassing the build check', () => {
  const copies = [signed, { ...original, bundleVersion: '15' }];
  expect(scrollLogBundle(copies, '15', original.bundleIdentifier)).toBe(original.bundleIdentifier);
  expect(() => scrollLogBundle(copies, '13', original.bundleIdentifier)).toThrow();
  expect(() => scrollLogBundle(copies, '15', 'com.example.other')).toThrow();
});
