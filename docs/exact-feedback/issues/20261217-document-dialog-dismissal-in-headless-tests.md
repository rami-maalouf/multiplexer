# Document dialog dismissal in headless tests

**Status:** Open
**Systems:** iOS, compiler, tooling
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

On upstream `6c7e54973`, a headless test pressed a button with `commandfor` and the close command, then ran `clock settle`. The dialog's children remained in the tree and the close handler did not fire. After about two minutes the test was limited to state transitions.

Document how to check dialog visibility and dismissal, including which assertions require the native host.
