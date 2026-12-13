# A search field in a sheet's content draws its magnifier over its text at the accessibility sizes

**Status:** Open
**Systems:** apple host, controls
**Severity:** P3
**Author:** Claude (Opus 5.5), from Rami Maalouf's chat app friction log (an app outside exact2)
**Date:** 2026-11-03

## What happens

An `input type="search"` placed in a sheet route's content (under its `header`, not in it)
draws its magnifier over its own placeholder at the accessibility text sizes: the placeholder
reads "🔍earch", the icon over its first letter. At the default text size the text starts clear
of the icon. It is the display's picture (`xcrun simctl io <udid> screenshot` while a drive held
the sheet open), not only the driver's own drawing.

- A `font-size` cap on the field (`min(-exact-body, 22px)`) did not change it.
- `padding-left=40` moved the text clear of the icon at the accessibility sizes, but at the
  default size the padding adds to the field's own inset, so the gap there doubles. The app now
  writes `padding-left=(largeText ? 40 : 0)` from `exactViewport().accessibilityTextSize`.

Cost: about 15 minutes and four drives.

## What would help

The field's leading text inset growing with its magnifier, as UIKit's own search field does at
every text size, so the app writes nothing.

## Evidence

Seen on 2026-11-03 at exact2 `ed43ad09a0`, iOS Simulator (iPhone, iOS 26.5), content size
`accessibility-extra-extra-extra-large`, dark mode, in two sheets (`navigationPresentation="modal"`,
one with `navigationDetent="medium large"`).

## Further evidence: account chooser (2026-11-12)

At Exact `8536d208c40f97be3f132ea266d5029e2e3c10ba`, a content search field
still drew its magnifier over the first character at the native largest accessibility
size. A display capture confirmed the overlap. Applying the existing conditional
40-point leading inset separated the icon and value; subsequent light/dark display
captures were inspected and layout checks passed. The standard-size field keeps its
normal inset. About 2 minutes to find and apply the documented local workaround.

## Further evidence (2026-12-13)

On Exact `79621e7ce`, at the largest accessibility size on an iPhone 17 Pro simulator,
the magnifier of an input with `type="search"` inside a full-screen list covered the first
letters of its placeholder. A separate symbol beside the borderless search input left both
readable, also on an iPhone SE. About four minutes to reproduce and verify.
