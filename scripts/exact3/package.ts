import { strict as assert } from 'node:assert';

export const simulatorID = 'org.exact.skeleton.mux3-core.development';
const deviceID = 'com.ramimaalouf.multiplexer.exact3';
const originalID = deviceID + '.contract';
const originalSimulatorID = 'org.exact.skeleton.mux-original-core.development';

type Manifest = {
  app: { id: string; name: string };
  host: { ios: { minimumOS: string; deviceFamily: string[]; statusBarHidden?: boolean; buildNumber?: string } };
  apple: { permissions: Record<string, string> };
};

// the local apple development host supplies a skeleton plist. keep its executable and scene configuration.
export function metadata(manifest: Manifest, built: Record<string, unknown>, platform: string) {
  const { app, host: { ios }, apple: { permissions } } = manifest;
  assert(platform === 'simulator' || platform === 'device');
  const original = app.id === originalID;
  assert(original || app.id === deviceID);
  const simulator = original ? originalSimulatorID : simulatorID;
  assert.equal(built.MinimumOSVersion, ios.minimumOS);
  assert.deepEqual(built.UIDeviceFamily, ios.deviceFamily.map(name => ({ iphone: 1, ipad: 2 })[name]));
  assert.equal(built.CFBundleIdentifier, simulator);
  // expo explore identifies simulator archives from the plist before launching them.
  const sdk = platform === 'simulator' ? 'iPhoneSimulator' : 'iPhoneOS';
  if (built.DTPlatformName !== undefined) assert.equal(built.DTPlatformName, sdk.toLowerCase());
  if (built.CFBundleSupportedPlatforms !== undefined) assert.deepEqual(built.CFBundleSupportedPlatforms, [sdk]);
  for (const key of ['NSMicrophoneUsageDescription', 'NSSpeechRecognitionUsageDescription', 'NSContactsUsageDescription', 'NSCameraUsageDescription']) {
    assert(permissions[key]?.trim(), 'missing ' + key);
  }
  for (const key of Object.keys(permissions)) assert(/^NS[A-Za-z]+UsageDescription$/.test(key));
  return {
    ...built, ...permissions,
    DTPlatformName: sdk.toLowerCase(),
    CFBundleSupportedPlatforms: [sdk],
    UIStatusBarHidden: ios.statusBarHidden ?? false,
    CFBundleIdentifier: platform === 'simulator' ? simulator : app.id,
    CFBundleName: app.name, CFBundleDisplayName: original ? 'Mux Exact' : 'Mux 3',
    CFBundleVersion: ios.buildNumber ?? '1', CFBundleIconFiles: ['Mux120.png', 'Mux180.png'],
    CFBundleURLTypes: [{ CFBundleURLSchemes: [original ? 'mux-original-experiment' : 'mux3-experiment'] }],
  };
}

if (import.meta.main) {
  const [manifest, platform] = Bun.argv.slice(2);
  const read = Bun.spawnSync(['plutil', '-convert', 'json', '-o', '-', 'Info.plist']);
  if (read.exitCode !== 0) throw Error(read.stderr.toString());
  const info = metadata(await Bun.file(manifest).json(), JSON.parse(read.stdout.toString()), platform);
  const write = Bun.spawnSync(['plutil', '-convert', 'xml1', '-o', 'Info.plist', '-'], { stdin: Buffer.from(JSON.stringify(info)) });
  if (write.exitCode !== 0) throw Error(write.stderr.toString());
}
