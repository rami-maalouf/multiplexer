surfaces: ios
agent: claude opus 5.5
task: a drifting mesh of soft colored light behind a chat app's list, opened by a pull past either end

### Rough
- the integration revision has no scroll-driven animation: `scroll-timeline` on a `list` was
  refused ("`list` has no attribute `scroll-timeline`") and `animation-timeline="scroll()"` was
  refused ("expected auto or a `--name`"). a later upstream revision documents scroll timelines
  (unclamped on Apple, so the rubber band moves a consumer), but its `animation-range` takes
  only lengths and percentages of `[0, max]`, with no `calc()`, so "the first 160 points past the
  list's end" cannot be written at all. so rows that spread apart and controls that glow with
  the pull were left out. about twenty minutes. what would help: a range relative to the end
  (`calc(100% + 160px)` or an `overscroll` range name), on a `list` too.
- a native view could not follow another node's scroll offset: no prop, event or handle gives a
  module view a scroller's live offset in the scroll's own frame. the view found the platform
  scroll view by its `testId` in the window and observed its offset (key-value observing), which
  reads the host's view tree. it works, but nothing promises it. about fifteen minutes. what
  would help: a native view prop that names a scroller (`follows="<id>"`) and a callback with
  its offset, insets and content size in the scroll frame.
- a native module's `frames` ticket stands still in a drive's held drag, even with `hold 7000
  during "state"` under `--timing platform`: the clock stayed near 600 ms, so a drive cannot film
  motion a native view draws. a launch outside the agent, with a test-only environment hook that
  set the offset, filmed it. about twenty-five minutes and five drives. what would help: a hold
  that moves the clock that `frames` reads, or a doc line that says it does not.
- `opacity=0` on a view whose child has `backgroundMaterial` left the blur drawn (seen once,
  not isolated): the platform blur ignores a parent's alpha. the view was removed with an `if`
  instead. about ten minutes. what would help: the host fading a material as the web does, or
  `check` naming the case.
- a drive refused a tap on a list because a full-screen native view after it "covers its middle".
  the message did not say that `pointer-events="none"` lets the tap through; it does. one drive.

### Lean in
- a module view's `ExactNativeFactory(for:)` gave the view the module, so `context.frames` drove
  the drift on the session clock, and only while the list was pulled.
- a scroll action that writes state only when the pull crosses the top (one write per pull)
  was enough to change the header around the light.

### Needed
- a scroll range past the end of a list, and a native view that can follow a scroller.
