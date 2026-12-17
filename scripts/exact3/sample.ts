import { sampleInbox } from '../../apps/multiplexer/sample.ts';

// relative timestamps let both hosts show the same conversations at the time of the visit.
const output = process.argv[2];
if (!output) throw new Error('expected a destination for SampleInbox.json');
const { rooms, messages } = sampleInbox(true, 0);
// the development conversation also exercises a focused exchange and two distinct receipts.
const annotated = messages.map(message => ({
  ...message,
  replyTo: ['maya-5', 'maya-7'].includes(message.id) ? 'maya-4' : undefined,
  read: message.own && message.id !== 'maya-7',
}));
await Bun.write(output, JSON.stringify({ rooms, messages: annotated }));
