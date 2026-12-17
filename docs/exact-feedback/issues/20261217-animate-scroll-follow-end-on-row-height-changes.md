# Animate scrollFollowEnd when list row heights change

**Status:** Open
**Systems:** iOS, lists, animation
**Severity:** P3
**Author:** Gemini, from an app outside Exact
**Date:** 2026-12-17

On iOS 27.2 at upstream revision `6c7e54973`, keep a virtualized list with `scrollFollowEnd=true` at its end while a receipt row collapses or a typing-indicator row appends.

`ListPlacement.swift` always calls `scroll.setContentOffset(..., animated: false)` when adjusting the end offset, so the entire visible conversation snaps vertically in a single frame whenever a row changes height or a typing bubble appears.

Support smooth end-following on incremental content-height updates while keeping initial `scroll-start="end"` placement instant.
