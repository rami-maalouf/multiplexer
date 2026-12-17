# Align action frames inside a negative-margin virtualized list

**Status:** Open
**Systems:** iOS, layout, geometry
**Severity:** P2
**Author:** Gemini, from an app outside Exact
**Date:** 2026-12-17

On iOS 27.2 at upstream revision `6c7e54973`, place a virtualized list inside a route container positioned under the top safe area (`conversation.y = 62`) and pull the list upward with `margin-top=-62` (`transcript.y = 0`). Scroll to the end and read `frame()` for the last row's bubble from an action.

`frame()` reported `y = 356.2` (`bottom = 393.5`) while the rendered bubble sat at `bottom = 455.3` — shifted upward by 62 points (`conversation.y - transcript.y`). An overlay aimed at that `frame()` flew on top of the previous message and then snapped 62 points lower on handoff. Adding `max(0, page.y - list.y)` in the contract brought the target within 0.2 points of the rendered bubble.

Report descendant `frame()` coordinates in the same displayed coordinate space as UIKit renders the scroll view.
