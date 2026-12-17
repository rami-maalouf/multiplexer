import { expect, test } from 'bun:test';
import { updateRecords } from './contracts';

test('keep nested attachment constructors and predicates inside a composer update', () => {
  const body = 'Composer(composer, attachments=fit.map(f => Attachment(file=chosenOf(f), photo=false)), text=(editing == "" ? draft : ""))';
  expect(updateRecords(body)).toBe('composer with { attachments: fit.map(f => Attachment(file=chosenOf(f), photo=false)), text: (editing == "" ? draft : "") }');
  expect(updateRecords('Composer(text=v)')).toBe('Composer(text=v)');
});

test('convert both timeline markers without changing message content', () => {
  expect(updateRecords('[Message(f, id="~older")].concat([Message(f, id="~typing", isOwn=false)])')).toBe(
    '[f with { id: "~older" }].concat([f with { id: "~typing", isOwn: false }])');
  expect(updateRecords('Composer(draft, text="a)b=c", replyTo="")')).toBe('draft with { text: "a)b=c", replyTo: "" }');
  expect(() => updateRecords('Composer(draft, text=v')).toThrow();
});
