surfaces: ios
agent: Gemini 4 Neon
task: fix scrolled-up send scroll, bubble alignment and handoff on iOS

### Rough

- `scrollIntoView(list, key, offset=1000000, behavior="smooth")` snapped to the end in one frame instead of scrolling smoothly. About 15 minutes of tracing `Reveal.swift` and `Reports.swift` showed that passing `offset=` routes to `restoreRowOffset`, which always passes `animated: false` and ignores `behavior="smooth"`. Switching to `block="end", behavior="smooth"` with matching `scroll-padding-bottom` on the list restored native smooth scrolling.
- `frame()` for a row inside a virtualized list pulled into the top safe area with negative `margin-top` returned `y` shifted upward by 62 points relative to the route container, causing a flying outgoing bubble to collide with the previous message before snapping 62 points down. About 20 minutes of frame measurement and live coordinate inspection isolated the mismatch between layout `list.y` (0) and route `conversation.y` (62). Adding `max(0, page.y - list.y)` to the row target aligned the landing within 0.2 points.
- changing `opacity` from `0` to `1` on a `swiperight` element whose `transition` only named `translate` still spring-faded `opacity` over ~160 ms via `GestureBridge`, leaving a brief ghosted bubble after an overlay handoff. Wrapping the swipeable element in a plain container holding `opacity` made the handoff instantaneous.
- `scrollFollowEnd=true` calls `setContentOffset(..., animated: false)` when a bottom receipt collapses or a typing indicator row appears, snapping the list in one frame.

### Lean in

- `scroll-padding-bottom` on a virtualized list worked directly with `scrollIntoView(..., block="end", behavior="smooth")` on UIKit without custom scroll code.
- `exact check ios` caught host compatibility immediately after every contract edit.

### Needed

- `scrollIntoView` with `offset` honoring `behavior="smooth"`, or a warning when `offset` overrides `behavior`
- `frame()` returning the same displayed vertical coordinate for rows inside a negative-margin scroll view as UIKit renders
- `GestureBridge` animating only the properties declared in `transition`
- optional smooth `scrollFollowEnd` adjustment when row heights change

### Checkpoints

- verified frame-by-frame at 16 fps in light and dark mode on an iPhone 17 simulator: smooth scroll to the end, bubble flight into the exact slot below the prior read marker, zero-frame handoff and keyboard retained.
- ran all 19 staged adapter and iOS admission tests plus all 17 offline simulator checks in both appearances.
