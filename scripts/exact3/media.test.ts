import { expect, test } from 'bun:test';
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const media = join(import.meta.dir, 'media');
const root = process.env.EXACT_ROOT;

test.skipIf(!root)('waveform actions preview, cancel, seek and switch messages without losing pause state', () => {
  const cwd = mkdtempSync(join(tmpdir(), 'mux-voice-'));
  try {
    cpSync(join(media, 'media-session'), join(cwd, 'modules/media-session'), { recursive: true });
    writeFileSync(join(cwd, 'app.json'), JSON.stringify({
      app: { id: 'org.example.voice', name: 'Voice' },
      packages: ['local/media-session'], grants: ['media.camera', 'media.microphone'],
      apple: { permissions: {
        NSCameraUsageDescription: 'Take a photo.',
        NSMicrophoneUsageDescription: 'Record a voice message.',
      } },
    }));
    // run the same handlers as the app with taps supplying the native event payloads.
    writeFileSync(join(cwd, 'app.contract'), `use VoicePosition, voice-seeker from "local/media-session"
component App:
  state openRoom = "room"
  state voiceRoom = "room"
  state voicePlaying = "one"
  state voicePaused = true
  state voiceSeek = 0
  state voiceFrom = 0
  state voiceTime = 0
  state scrubOn = ""
  state scrubAt = 0
  state scrubbing = false
${readFileSync(join(media, 'seek.contract'), 'utf8')}
  view:
    column:
      voice-seeker voiceID="one" seconds=12 fraction=scrubAt scrubbed=previewVoice landed=seekVoice width=180 height=44
      button "Drag" testId="drag" press=previewVoice(VoicePosition(message="one", seconds=12, fraction=0.5))
      button "Cancel" testId="cancel" press=previewVoice(VoicePosition(message="one", seconds=12, fraction=-1))
      button "Seek" testId="seek" press=seekVoice(VoicePosition(message="one", seconds=12, fraction=0.5))
      button "Switch" testId="switch" press=seekVoice(VoicePosition(message="two", seconds=5, fraction=1))
`);
    writeFileSync(join(cwd, 'app.test.contract'), `test "cancel a drag without seeking":
  tap "drag"
  expect state scrubbing == true
  expect state scrubAt == 0.5
  expect state voiceTime == 0
  tap "cancel"
  expect state scrubbing == false
  expect state voiceSeek == 0
test "seek the paused message twice then start a different one":
  tap "seek"
  expect state voiceTime == 6
  expect state voicePaused == true
  tap "seek"
  expect state voiceSeek == 2
  tap "switch"
  expect state voicePaused == false
  expect state voicePlaying == "two"
  expect state voiceTime == 4.75
  expect state voiceFrom == 4.75
`);
    for (const args of [['check', 'ios'], ['test']]) {
      const run = Bun.spawnSync([join(root!, 'target/debug/exact'), ...args, '--json'], { cwd });
      expect(run.exitCode, run.stderr.toString() + run.stdout.toString()).toBe(0);
      const report = JSON.parse(run.stdout.toString());
      expect(report.verdict).toBe('pass');
      if (args[0] === 'test') expect(report.result.tests).toHaveLength(2);
    }
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
});
