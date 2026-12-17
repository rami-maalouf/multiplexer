# Migrate glass tint on custom buttons

**Status:** Open
**Systems:** iOS, migration, runtime
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `6c7e54973`.

On iOS a custom button with glass material retained its white foreground and lost its colored fill after migration. The source still used -exact-tint-color. Changing it to -exact-glass-tint made the label legible. A nested glass control also blurred into its parent. Use the glass property for material tint and warn about ignored tint values.
