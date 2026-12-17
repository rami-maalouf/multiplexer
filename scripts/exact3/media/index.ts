import { cpSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

// retain the shipping screens and route media through the local apple provider.
export function adaptMedia(dir: string) {
  const name = 'local/media-session';
  const file = join(dir, 'app.json');
  const manifest = JSON.parse(readFileSync(file, 'utf8'));
  manifest.packages = [...new Set([...(manifest.packages ?? []), name])];
  manifest.grants = [...new Set([...(manifest.grants ?? []), 'media.camera', 'media.microphone'])];
  manifest.apple ??= {};
  manifest.apple.permissions = {
    NSCameraUsageDescription: 'Take a photo for a conversation.',
    NSContactsUsageDescription: 'Match your contacts to chats on this iPhone. Your address book stays on this device.',
    NSMicrophoneUsageDescription: 'Record voice messages for your chats.',
    NSSpeechRecognitionUsageDescription: 'Transcribe a voice message on this device when you choose to.',
    ...manifest.apple.permissions,
  };
  writeFileSync(file, JSON.stringify(manifest, null, 2) + '\n');
  cpSync(join(import.meta.dir, 'media-session'), join(dir, 'modules/media-session'), { recursive: true });

  function adapt(contract: string, changes: [string | RegExp, string][]) {
    const path = join(dir, contract + '.contract');
    let code = readFileSync(path, 'utf8');
    for (const [before, after] of changes) {
      const updated = code.replace(before, after);
      if (updated === code) throw new Error(`missing media binding in ${contract}: ${before}`);
      code = updated;
    }
    writeFileSync(path, code);
  }
  adapt('voice-members', [
    ['@exact/media-capture', name],
    ['@exact/recording', name],
    ['use getUserMedia,', 'use VoicePosition, openMicrophone,'],
    ['getUserMedia(audio=true)', 'openMicrophone()'],
    // the apple bridge discards thrown error codes. return permission refusals as data.
    ['        if recording == "opening":', `        if s.denied && recording == "opening":
          showModal("microphone-off")
          recording = "idle"
          recordingRoom = ""
        elif recording == "opening":`],
    ['  state takes = 0\n', ''],
    [/          let take = takes \+ 1\n          takes = take\n          send recordStarted = startMediaRecorder\(stream=s\.id, path=.*\)/,
      '          send recordStarted = startMediaRecorder(stream=s.id)'],
    ['mediaRecorderState(recorder=recorder, interval=250)', 'mediaRecorderState() when recorder != ""'],
    // the player seeks only on an explicit request, never on an elapsed-time update.
    ['  state voiceFrom = 0', '  state voiceFrom = 0\n  state voiceSeek = 0'],
    [/  \/\/ moving through a voice message[^]*?(?=  \/\/ the player paused)/,
      readFileSync(join(import.meta.dir, 'seek.contract'), 'utf8')],
  ]);
  adapt('camera-members', [
    ['@exact/media-capture', name],
    ['@exact/camera', name],
    ['use getUserMedia,', 'use openViewfinder,'],
    [', MediaTrackConstraints from', ' from'],
    [/  \/\/ the camera that faces cameraFacing[\s\S]*?(?=  derive cameraOpenFailure)/, ''],
    ['getUserMedia(video=true, videoConstraints=cameraFacingOnly)', 'openViewfinder(facingMode="environment")'],
    ['derive cameraRefused = ', 'derive cameraRefused = (match cameraOpened { case some(s) => s.denied, case none => false }) || '],
    [/        nav = back\(nav\)\n(        attachPhotos\([\s\S]*?photo=true\)\]\))/, '$1\n        nav = back(nav)'],
    ['takePhoto, Photo from', 'takePhoto, TakenPhoto from'],
    ['cameraShot as shape Photo', 'cameraShot as shape TakenPhoto'],
  ]);
  adapt('transcribe-members', [
    ['from "@exact/speech-recognition"', `from "${name}"`],
    ['speechRecognitionState(recognition=recognitionId, interval=250)', 'speechRecognitionState() when recognitionId != ""'],
    ['startSpeechRecognition(path=transcribeFile.path, processLocally=true, continuous=true)', 'startSpeechRecognition(path=transcribeFile.path)'],
  ]);
  adapt('camera', [
    [/^/, `use camera-preview from "${name}"\n`],
    [/exact-camera srcObject=track\s+tapToFocus=true\s+pinchToZoom=true\s+object-fit="contain"/, 'camera-preview track=track'],
  ]);
  adapt('voice', [
    [/^/, `use audio-waveform, voice-seeker from "${name}"\n`],
    // a typed view event must forward a root action without partially bound arguments.
    ['    down: action', '    message: string\n    seconds: number'],
    ['    scrubDown: action', '    message: string'],
    [/^ +(?:scrubDown|scrubDrop|drop): action\n/gm, ''],
    [/down=scrubDown,(?=\n +tap=scrubTap,\n +drag=scrubDrag,\n +drop=scrubDrop,\n +identifier=`)/,
      'message=message, seconds=seconds,'],
    [/down=scrubDown,(?=\n +tap=scrubTap,\n +drag=scrubDrag,\n +drop=scrubDrop,\n +identifier="voice-draft-wave")/,
      'message="draft", seconds=seconds,'],
    [/^ +drop=scrubDrop,\n/gm, ''],
    [/        touch-action="pan-y"\n        pointerdown=down[^]*?        VoiceBars\((.*)\)/,
      `        position="relative"
        VoiceBars($1)
        voice-seeker voiceID=message seconds=seconds fraction=played scrubbed=drag landed=tap
          position="absolute" top=0 bottom=0 left=0 right=0`],
  ]);
  adapt('app', [
    [/^/, `use voice-playback from "${name}"\n`],
    [/scrubDown=scrubDown\(m\.id, .*\),/g, 'message=m.id,'],
    [/^ +scrubDown=scrubDown\("draft", .*\),\n/m, ''],
    [/scrubTap=scrubLand\(.*\),\n +scrubDrag=scrubDrag\(.*\),\n +scrubDrop=scrubDrop\(.*\)/g,
      'scrubTap=seekVoice, scrubDrag=previewVoice'],
    [/              audio voiceSrc id="voice-player"[^]*?testId="voice-player"/,
      `              voice-playback file=voiceSrc voiceID=voicePlaying silenced=voicePaused offsetSeconds=voiceFrom
                speed=voiceSpeed seekSerial=voiceSeek
                ticked=voiceTimed completed=voiceEnded interrupted=voiceStopped resumed=voiceStarted
                position="absolute" width=1 height=1 pointer-events="none" aria-hidden=true
                id="voice-player" testId="voice-player"`],
  ]);
}
