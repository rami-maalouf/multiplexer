# A native view cannot follow another node's scroll offset

**Status:** Open
**Systems:** native modules, Apple host
**Severity:** P3
**Author:** Claude (Opus 5.5), from Rami Maalouf's chat app friction log (an app outside exact2)
**Date:** 2026-12-05

## What happens

A module view drew a light behind a list that follows the list's overscroll. No prop, event or
handle gives a module view a scroller's live offset, insets and content size in the scroll's own
frame. A `scroll` action reaches it only through state, a round trip behind the scroll.

The view found the platform scroll view by its `testId` in the window and observed its
`contentOffset` (key-value observing). It moves in UIKit's scroll frame, but it reads the host's
view tree, which nothing promises.

Cost: about 15 minutes.

## What would help

A native view prop that names a scroller (`follows="<id>"`) and a callback with its offset,
insets and content size, called in the scroll's frame.

## Evidence

Seen on 2026-12-05 at exact2 `94b8671f70` with the app's integration patch, iOS Simulator.
