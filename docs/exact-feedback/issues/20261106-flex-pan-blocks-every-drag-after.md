# A liquid-glass flex pan stays `.changed` after a return and blocks every drag

**Status:** Open
**Systems:** Apple host (iOS)
**Severity:** P1
**Author:** Auto (Composer), from Rami Maalouf's chat app friction log (an app outside exact2)
**Date:** 2026-11-06

Local state: local `isEnabled` release workaround tried and reverted; did not fix on device.

## What happens

After the app returns from the background on a physical iPhone, vertical scrolling, row
swipes and the interactive back swipe all stop working; taps still work. Switching tab or
screen remounts the tree and recovers. Simulator returns never reproduced it.

A host log written to `Library/Caches/scroll-return.log` on a freeze showed, after the
finger lifted, `_UIFlexInteractionPanGestureRecognizer` on the Exact window still in
`state=2` (`.changed`), with `delegate=_UIFlexInteraction`. Later dead drags also left
`_UIParallaxTransitionPanGestureRecognizer` in `.changed`. List pans stayed
`enabled=true` / `pan=0`; the freeze was other recognizers waiting on the stuck one.

Cost: prior diagnostic work plus about 20 minutes to pull and read the phone log once a
freeze was captured.

## What would help

- On `didBecomeActive`, and when a drag ends with no scroll motion while a recognizer is
  still began/changed, force-end those recognizers (toggling `isEnabled` cancels them).
- A durable fix: liquid-glass `_UIFlexInteraction` must not leave its pan in `.changed`
  across suspension or after a cancelled touch; Exact's glass surfaces should not attach a
  flex pan that outranks scroll and interactive-back without ending cleanly.
- Keep (or thin) the scroll-return file log until phones stop freezing.

## Evidence

Physical iPhone, app with Exact integration at `584858860a` (scroll-return file log).
Freeze after return=2; first five ≥30pt drags `moved=false` with
`_UIFlexInteractionPanGestureRecognizer[state=2 … view=ExactWindow]`; `stuck` lines for
the transcript and the inbox list; drags 7–8 moved once the flex pan was gone.
Tried locally: Exact `e2b58b6992` toggled `isEnabled` on began/changed recognizers on return
and after a dead drag. On the phone that did not stop the freeze (returns often logged
`recognizers-released=0`; the freeze remained). Reverted as `4251663c25`. The diagnostic file
log stays.

## 2026-12-12 follow-up

A phone logged an enabled, stationary list at an interior offset after the eight detailed drag samples had run out. This trace cannot identify the blocker. The original observer also missed navigation sheets, counted some horizontal back gestures and attributed touches to covered lists.

On an iOS simulator at the pinned integration, switching apps mid-drag on an interactive glass search control put a flex pan into the changed state at resignation. A plain button inside passive glass removed that pan in three repeated trials. A presented native menu can still have its own flex interaction. Neither simulator build reproduced a persistent freeze.

The new observer follows the scroll view in the touch ancestry, watches modal mounts, excludes outward boundary drags, keeps a stalled sample beyond the first eight, and checks active recognizers after dispatch. It makes no gesture resets. Physical confirmation remains open.

## Home swipe follow-up (2026-12-12)

A fresh physical reproduction on the instrumented host showed a different failure. A swipe starting 16 points from the bottom reached a row. The system cancelled it during Home. The pan remained failed through background and reactivation, with no active glass recognizer. The observer missed the next attempted drags. This evidence does not support attributing this incident to glass. A failed recognizer during cancellation alone is normal. Its persistence across the next contacts is the concern.

A regular synthetic swipe only scrolled the list. Using a simulator edge contact that went Home and verifying the same process resumed reproduced the initial cancellation in two screens. On the simulator the pan reset, so the sustained physical failure was not reproduced. Restricting the original hit to the window within the bottom indicator strip avoided feeding that contact into scroll views. The first drag moved the rows across twenty returns including a grouped list, a sheet and a transcript with the keyboard open. Add a native test operation that exercises Home and checks the restored process. Physical verification remains open.

## Device verification (2026-12-12)

The trace attributed to the intermediate release came from an older installation with a separate container. It cannot establish that the intermediate change failed. A temporary trace around window dispatch in an isolated installation showed that Home contacts in the indicator strip landed on the window, and the first subsequent list drag moved. After updating the affected installation in place, the user reported that scrolling worked. The first drag moved on four consecutive returns across two lists, with six successful post-return drags. The update combined two changes, so neither one can be identified as the sole fix. The persistent failure was never reproduced independently on the simulator.

A native trace should stamp each launch with a build number and identify the selected installation to the local collector. An in-place update preserves the previous launch's log. A recognizer can miss every drag during the fault, so an optional dispatch trace would also help.
