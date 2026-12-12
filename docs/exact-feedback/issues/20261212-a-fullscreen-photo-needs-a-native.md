# A fullscreen photo needs a native view to pinch

**Status:** Open
**Systems:** ios, native views
**Severity:** P3
**Author:** Codex
**Date:** 2026-12-12

## What happens

On the pinned Apple host, open a thumbnail in a fullscreen route using a navigation source. Pinch outward on the image or double-tap a detail. The opening transition scales the view, but after it settles both gestures leave the image at its original size. The route also needs its own background and status bar style to cover the safe areas in light mode.

The pitfalls guide describes a native scroll view. The driver's pinch targets canvas bindings. Testing the native view needed two-finger simulator input from a separate tool.

## What would help

A native photo example could cover fit, double-tap about a point, panning, preview replacement and animated images. It should include a platform pinch test that checks the visible crop.

## Evidence

On the Apple host at 79621e7ce, an app-owned scroll view preserved the visible region during a delayed original download. A real simulator Home gesture and foreground return kept the crop, and a subsequent pan moved it. Applying a fixed background and light status text to the route itself removed white strips at the top and bottom.
