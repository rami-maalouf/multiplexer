# A scroll-driven animation cannot address the distance past a list's end

**Status:** Open
**Systems:** compiler, motion, lists, docs
**Severity:** P3
**Author:** Claude (Opus 5.5), from Rami Maalouf's chat app friction log (an app outside exact2)
**Date:** 2026-12-05

## What happens

At the integration revision a `list` refuses `scroll-timeline`, and `animation-timeline` refuses
`scroll()` ("expected auto or a `--name`"). A later upstream revision documents scroll timelines,
unclamped on Apple, so the rubber band past either end moves a consumer. But `animation-range`
takes only lengths and percentages of `[0, max]`, with no `calc()`. A pull past the top is
writable (`0px -160px`); a pull past the end ("the first 160 points after 100%") is not.

So motion that follows how far a list is pulled past its end (rows that spread apart, a control
that glows) cannot be authored, and a scroll action that writes state each frame is the only way.

Cost: about 20 minutes; the effect was left out.

## What would help

- `scroll-timeline` on a `list`.
- A range relative to the end: `calc(100% + 160px)`, or a range name for the overscroll past
  each end.

## Evidence

Refusals seen on 2026-12-05 at exact2 `94b8671f70` with the app's integration patch. The range
grammar read in upstream `27938fbdb` (`contract/lower/src/values.rs`, `BadAnimationRange`).
