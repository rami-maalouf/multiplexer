# Explain conflicts between route and column presentation

**Status:** Open
**Systems:** iOS, migration, runtime
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `6c7e54973`.

A column requesting fullscreen on an ordinary route got a system back button in addition to Done. Declaring fullscreen on the route removed the back button but hid the large title. The keyboard then covered a nested conversation even with resizes-content. Keeping the normal stack and placing the heading and Done in the screen restored both the title and keyboard resizing. Diagnose conflicting presentations and cover nested keyboard layout in a navigation test.
