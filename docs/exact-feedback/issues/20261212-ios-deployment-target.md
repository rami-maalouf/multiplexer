# The standalone Swift target ignores the declared iOS minimum

**Status** Open on the tested upstream revision
**Systems** Apple build and plist
**Severity** P2
**Author** Codex, from an external app
**Date** 2026-12-12

## Evidence

On Exact 3 at `8de994f7`, set `host.ios.minimumOS` to `"17.0"` and call
`UIContentUnavailableConfiguration.empty()` in an app-owned view. The
simulator build fails because the API requires iOS 17. Replace it with a
label and inspect the result. Both the plist and the executable report
iOS 16.0. Overriding the Swift target at the final invocation worked.

## What would help

Use the same validated minimum for the simulator compiler, device compiler
and bundle. Reject a requested minimum below the linked host minimum.

## Local verification

The test view compiled on the branch at `55628e0d`. Both the simulator
and device executables reported a minimum of 17.0. Their plists agreed
before packaging. A test also rejects 15.9 against the 16.0 host floor.
