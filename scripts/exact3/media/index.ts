import { cpSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

// retain the shipping contracts. only the capture and speech apis changed.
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
    ['use getUserMedia,', 'use openMicrophone,'],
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
  adapt('voice', [[/^/, `use audio-waveform from "${name}"\n`]]);
}
