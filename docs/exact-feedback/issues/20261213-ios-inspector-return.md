# A detail button stops responding after an iPad inspector closes

**Status:** Open
**Systems:** Apple host, navigation
**Severity:** P2
**Author:** Codex, from an external app
**Date:** 2026-12-13

## Reproduction

Build a standalone simulator app at Exact 3 revision `d746e3cc` with
the following Contract. Use the release build so the test substitutions
are out of the picture.

```text
routes nav:
  home "/":
    detail "/detail"
    info "/info"

component App:
  action showDetail:
    nav = push(nav, "/detail")
  action inspect:
    nav = push(nav, "/info")
  action close:
    nav = back(nav)
  view:
    main navigationBack="back" navigationKey=`${top(nav).id}` width="100%" height="100%":
      for e in stack(nav) key=e.id:
        if e.name == "home":
          column navigationKey=`${e.id}` navigationSplit="split" gap=16 padding=24:
            text "Inbox"
            button press=showDetail testId="open-detail":
              text "Conversation"
        if e.name == "detail":
          column navigationKey=`${e.id}` gap=16 padding=24:
            text "Conversation"
            button press=inspect testId="open-info":
              text "Details"
        if e.name == "info":
          column navigationKey=`${e.id}` navigationPresentation="modal" navigationInspector=true gap=16 padding=24:
            text "Details"
            button press=close testId="close-info":
              text "Done"
```

On an iPad Pro 13-inch simulator with iOS 27.2, tap Conversation,
Details and Done. Wait for the third column to disappear. Tap Details
again. The second tap should show Done again.

## Evidence

In both development and release builds the second tap did nothing.
The accessibility snapshot reported that the Details button was enabled
and hittable. A real tap at the center of its frame hit the surrounding
content. The same release binary on iPhone 17 Pro showed and closed a
sheet twice, then returned to the inbox in one Back action.

When the inspector attached, the scene no longer marked the detail
button inert. UIKit still had both `isEnabled` and
`isUserInteractionEnabled` set to false. The change to the detail
column had already refreshed the button's accessibility state before
the host used that state to choose which controls to update.

## Local verification

The same problem can occur on a phone without an inspector. The test
`native_controls_remain_live_across_publications` passed when it stopped
at Back. Changing the returning button's title and pressing it again
gave `walk control covered: Show again` on the original host.

After moving input selection ahead of content updates, the iPad and
iPhone release builds both opened and closed Details twice. The
compiled Contract plan was identical to the one used before the fix.
On the separate branch `fix/ios-inspector-return` at `1fd43d81`, the
extended callback test also reached the detail route a second time in
both development and release. The run used the installed 27.2 runtime
and the independent development test substitutions for this revision.

## What would help

Choose the controls whose input state must change before refreshing
accessibility. Check a button whose title or layout changes as its pane
becomes active. LLP 1263.001 D1 requires input to work in both columns
after the host confirms attachment.
