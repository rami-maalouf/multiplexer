# Keep the final line visible in growing text areas

**Status:** Open
**Systems:** iOS, text, layout
**Severity:** P2
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

On upstream `6c7e54973` on the iOS 27.2 simulator, a growing one-row textarea at 260 points wide, with 13 points of vertical padding and a line height of 1.25, grew to about 90 points. Its accessibility value contained the entire three-line draft. The screenshot showed only the first two lines. This happened even with short paced inputs and no queue refusals.

Keeping the same text and using native line metrics restored the third line and the caret. Check that the height the layout engine assigns matches the text view's fitted height at fractional line sizes and pixel scales.
