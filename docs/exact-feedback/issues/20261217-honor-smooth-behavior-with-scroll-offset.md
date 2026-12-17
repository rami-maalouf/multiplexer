# Honor smooth behavior when scrollIntoView passes an offset

**Status:** Open
**Systems:** iOS, lists, scrolling
**Severity:** P2
**Author:** Gemini, from an app outside Exact
**Date:** 2026-12-17

On iOS 27.2 at upstream revision `6c7e54973`, scroll a virtualized list upward, append a new row, and call `scrollIntoView("transcript", lastKey, offset=1000000, behavior="smooth")`.

The list jumps to the bottom in a single frame instead of scrolling smoothly. In `host_commands.rs`, any numeric `offset` encodes `RevealPosition::Offset`, discarding `behavior`. On iOS, `Reveal.swift` dispatches that variant to `restoreRowOffset`, which always calls `setContentOffset(..., animated: false)`. Replacing `offset=1000000` with `block="end", behavior="smooth"` and matching `scroll-padding-bottom` on the list restored native smooth scrolling.

Honor `behavior="smooth"` for offset reveals or diagnose when `offset` overrides `behavior`.
