# Document scrolling for in-page shared elements

**Status:** Open
**Systems:** Apple motion, scroll views, recipes
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-16

When a composer becomes a row in a list that follows its end, it matters which animation controls scrolling. The motion recipe does not explain what happens to enclosing scroll views when the destination is offscreen. In the iOS host at `79621e7ce`, `FlightsIOS.swift` calls `scrollIntoView` after the batch, before resolving the destination. An explicit overlay allowed the list to keep its own smooth following.

Document the automatic scroll and its timing next to `sharedElement`. A sentence covering the interaction with `scrollFollowEnd` would avoid reading the host implementation.
