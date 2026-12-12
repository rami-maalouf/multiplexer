# Native package schema errors hide checkout mismatches

**Status** Open
**System** Apple build and package resolution
**Severity** P3
**Date** 2026-12-11

Build an older project with a newer checkout, then switch back to its pinned checkout while retaining the newer installed local packages. The design rename warning disappears, but the compiler reports a clipboard declaration error about the allowed values of `origin`. Reinstalling matching packages fixes it without any contract edits.

When installed local package metadata differs from the selected framework copy, name the two paths and suggest refreshing the installation.
