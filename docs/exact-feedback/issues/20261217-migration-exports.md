# List replacements for removed standard module exports

**Status:** Open
**Systems:** Migration, Contract, standard library
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `ed529cc29`.

After following the migration checklist and running `contract migrate` on 63 files, compiling each Apple target still reported six unavailable module imports and eight unavailable named exports. The missing clipboard grant had a direct fix. The old clipboard shape, notification events and functions, media capture, camera, recording, speech recognition and browser integration require individual investigation.

Provide a versioned table of replacements and explicitly identify capabilities that need native implementations.
