# A native module's frames ticket stands still during a drive's held drag

**Status:** Open
**Systems:** agent drives, native modules, docs
**Severity:** P3
**Author:** Claude (Opus 5.5), from Rami Maalouf's chat app friction log (an app outside exact2)
**Date:** 2026-12-05

## What happens

A module view animates with `context.frames` while a list is held past its edge. In a drive,
`tap "<list>" drag 0 330 over 600 hold 7000 during "state"` under `--touch platform --timing
platform` held the list, but the clock stayed near 600 ms, so the ticket did not run and a screen
recording showed no motion. The docs say such a hold moves the clock on real time.

A normal launch, with a test-only environment hook that set the offset, filmed the motion.

Cost: about 25 minutes and five drives.

## What would help

A held drag that moves the clock `frames` reads, or a doc line that says it does not and how to
film native motion.

## Evidence

Seen on 2026-12-05 at exact2 `94b8671f70` with the app's integration patch, iOS Simulator.
