# Show binding locations in literal color admission errors

**Status:** Open
**Systems:** iOS, compiler, tooling
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

On upstream `6c7e54973`, the iOS compiler accepted the sources. The iOS host check first listed unsupported features by file and line. The native build reported a date-time field and numeric plan IDs. Finding equivalents for keyboard handling, size observation and visibility took about three minutes.

After those fixes, the second host check reported only `regions.style-binding.computed` (1) and `style-binding.computed` (11) for the whole plan. Reducing the app took about six more minutes. Explicit enabled and disabled ink in grouped lists, SVG paths using `currentColor` and three literal typing animation delays cleared successive failures.

Use the same source map for both checks. For implicit styles, include the element responsible and the style selected by the compiler.
