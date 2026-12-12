# The standalone Apple bundle omits declared device purposes

**Status** Open on the tested upstream revision
**Systems** Apple build and plist
**Severity** P2
**Author** Codex, from an external app
**Date** 2026-12-12

## Evidence

On Exact 3 at `8de994f7`, build a standalone native view with camera,
microphone, contacts and speech recognition descriptions in
`apple.permissions`. The simulator build succeeds. Reading the app’s
`Info.plist` shows none of the four keys. Adding the missing purpose
strings before signing made them available.

## What would help

Include the declared iOS device purposes when linking a native view.
Check the resulting bundle and prevent unrelated plist overrides.

## Local verification

On the local branch at `55628e0d` the simulator and device builds retained
all four descriptions before signing. The build accepts device usage
descriptions from the existing table and rejects an unrelated bundle key,
an empty purpose and malformed XML characters.
