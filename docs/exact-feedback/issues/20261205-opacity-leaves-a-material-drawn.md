# A parent's opacity leaves a `backgroundMaterial` blur drawn; a covering native view blocks a drive's tap

**Status:** Open
**Systems:** Apple host, agent drives
**Severity:** P3
**Author:** Claude (Opus 5.5), from Rami Maalouf's chat app friction log (an app outside exact2)
**Date:** 2026-12-05

## What happens

- `opacity=0` (with a transition) on a view whose child has `backgroundMaterial` left the blur
  drawn on iOS (seen once, not isolated): the platform blur view ignores a parent's alpha. The
  view was removed with an `if` instead.
- A full-screen native view placed after a list made a drive refuse `tap "<list>" drag ...`:
  "node #968 covers its middle". `pointer-events="none"` on the native view let it through; the
  message did not name it.

Cost: about 10 minutes and one drive.

## What would help

The host fading a material with its parent, or `check` naming the case; the covering message
naming `pointer-events="none"`.

## Evidence

Seen on 2026-12-05 at exact2 `94b8671f70` with the app's integration patch, iOS Simulator.
