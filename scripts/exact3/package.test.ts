import { expect, test } from 'bun:test';
import manifest from '../../apps/mux3/app.json';
import { metadata, simulatorID } from './package';

const host = {
  CFBundleExecutable: 'Skeleton',
  CFBundleIdentifier: simulatorID,
  MinimumOSVersion: '17.0',
  UIDeviceFamily: [1, 2],
  UIApplicationSceneManifest: { UIApplicationSupportsMultipleScenes: false },
};

test('the development bundle keeps the host scene and includes the permission prompts', () => {
  const simulator = metadata(manifest, host, 'simulator');
  expect(simulator).toMatchObject({ ...host, ...manifest.apple.permissions });
  expect(simulator.CFBundleVersion).toBe(manifest.host.ios.buildNumber);
  expect(simulator.UIStatusBarHidden).toBe(false);
  expect(simulator.DTPlatformName).toBe('iphonesimulator');
  expect(simulator.CFBundleSupportedPlatforms).toEqual(['iPhoneSimulator']);
  const device = metadata(manifest, host, 'device');
  expect(device.DTPlatformName).toBe('iphoneos');
  expect(device.CFBundleSupportedPlatforms).toEqual(['iPhoneOS']);
  expect(device.CFBundleIdentifier).toBe('com.ramimaalouf.multiplexer.exact3');
  expect(device.CFBundleURLTypes).toEqual([{ CFBundleURLSchemes: ['mux3-experiment'] }]);
});

test('reject mismatched hosts and unsafe overrides before signing', () => {
  expect(() => metadata(manifest, { ...host, DTPlatformName: 'iphoneos' }, 'simulator')).toThrow();
  expect(() => metadata(manifest, { ...host, CFBundleSupportedPlatforms: ['iPhoneSimulator'] }, 'device')).toThrow();
  for (const changes of [{ UIDeviceFamily: [1] }, { MinimumOSVersion: '18.0' }, { CFBundleIdentifier: 'com.ramimaalouf.multiplexer' }]) {
    expect(() => metadata(manifest, { ...host, ...changes }, 'simulator')).toThrow();
    expect(() => metadata(manifest, { ...host, ...changes }, 'device')).toThrow();
  }
  const shipping = { ...manifest, app: { ...manifest.app, id: 'com.ramimaalouf.multiplexer' } };
  expect(() => metadata(shipping, host, 'device')).toThrow();
  for (const override of [{ NSMicrophoneUsageDescription: ' ' }, { CFBundleExecutable: 'other' }]) {
    const permissions = { ...manifest.apple.permissions, ...override };
    expect(() => metadata({ ...manifest, apple: { permissions } }, host, 'device')).toThrow();
  }
  expect(() => metadata(manifest, host, 'macos')).toThrow();
});

test('the original screens install separately from both the preview and production app', () => {
  const source = { ...manifest, app: { ...manifest.app, id: 'com.ramimaalouf.multiplexer.exact3.contract' } };
  const bundle = { ...host, CFBundleIdentifier: 'org.exact.skeleton.mux-original-core.development' };
  const result = metadata(source, bundle, 'simulator');
  expect(result.CFBundleIdentifier).toEqual(bundle.CFBundleIdentifier);
  expect(result.CFBundleURLTypes).toEqual([{ CFBundleURLSchemes: ['mux-original-experiment'] }]);
  expect(metadata(source, bundle, 'device').CFBundleIdentifier).toEqual(source.app.id);
  expect(() => metadata(source, host, 'simulator')).toThrow();
  expect(() => metadata(manifest, bundle, 'device')).toThrow();
});
