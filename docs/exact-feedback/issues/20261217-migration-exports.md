# List replacements for removed standard module exports

**Status:** Open
**Systems:** Migration, Contract, standard library
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `ed529cc29`.

After following the migration checklist and running `contract migrate` on 63 files, compiling each Apple target still reported six unavailable module imports and eight unavailable named exports. The missing clipboard grant had a direct fix. The old clipboard shape, notification events and functions, media capture, camera, recording, speech recognition and browser integration require individual investigation.

Testing again at `904e0aa8a` reproduced the same fourteen errors. Once the
imports were adapted, converting record updates and changing the textarea
key event to keydown took another three minutes. The diagnostic included
the replacement syntax. The migrator could apply those edits directly.

The clipboard PNG operation imported from TypeScript but the iOS check
rejected `modules.send`. A local provider compiled after about two minutes
of isolation. Replacing the previous session view, change notifications and
file roots took about ten minutes. A mounted anchor, a resource stream and
scoped native file paths allowed the original data module to compile with
all 91 named functions.

Provide a versioned table of replacements, annotate each export with its
supported targets and document how to migrate a native module.
