import { expect, test } from 'bun:test';
import { previewURL, publishPreview } from './publish-ios-preview.ts';

const current = { id: 'nb2nfrv68c', bundleId: 'com.ramimaalouf.multiplexer', version: '7', revision: 5, adhoc: { teamName: 'Rami Maalouf' } };
const next = { ...current, version: '8', revision: 6 };
type State = Omit<typeof current, 'adhoc'> & { adhoc?: typeof current.adhoc };

function run(states: State[], calls: string[], build = '8') {
  return publishPreview(build, {
    readDrop: async () => {
      const state = states.shift();
      if (!state) throw new Error('unexpected read');
      return state;
    },
    build: ([number]) => { calls.push(`build ${number}`); return 'Mux.ipa'; },
    upload: ipa => { calls.push(`upload ${ipa}`); },
  });
}

test('a shared update checks the same drop again and confirms the new public build', async () => {
  const calls: string[] = [];
  expect(previewURL).toBe('https://appdrop.app/d/nb2nfrv68c');
  await run([current, current, next], calls);
  expect(calls).toEqual(['build 8', 'upload Mux.ipa']);
});

test('recipient signing, another drop, a different bundle or a reused build stops before packaging', async () => {
  for (const state of [{ ...current, adhoc: undefined }, { ...current, adhoc: { teamName: 'Other team' } },
    { ...current, id: 'other' }, { ...current, bundleId: 'org.example' }, next]) {
    const calls: string[] = [];
    await expect(run([state], calls)).rejects.toThrow();
    expect(calls).toEqual([]);
  }
});

test('changing the mode or publishing concurrently during packaging stops the upload', async () => {
  for (const state of [{ ...current, adhoc: undefined }, next]) {
    const calls: string[] = [];
    await expect(run([current, state], calls)).rejects.toThrow();
    expect(calls).toEqual(['build 8']);
  }
});

test('a successful upload without a matching public revision is reported as unverified', async () => {
  await expect(run([current, current, current], [])).rejects.toThrow('could not be confirmed');
});
