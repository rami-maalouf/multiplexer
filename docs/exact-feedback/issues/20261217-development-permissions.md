# Report permission strings omitted from the development bundle

**Status:** Open
**Systems:** Apple host, packaging, permissions
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `ed529cc29`.

The development core build linked the native views and returned a bundle. Its plist omitted the declared microphone, speech recognition, contacts and camera explanations as well as `UIStatusBarHidden`. A packaging check caught this before the first permission request. We applied the declarations to a staging copy and signed it after verification.

Document the fields applied by this host and warn about unapplied permission descriptions in the build report.

On the same revision, Expo Explore 0.23.1 rejected a simulator app as a device build. The executable's build command reported `IOSSIMULATOR`, but both `DTPlatformName` and `CFBundleSupportedPlatforms` were missing. Adding the matching platform metadata before signing let Explore capture five screens with the same executable. Include these fields in development bundles for the selected Apple SDK.
