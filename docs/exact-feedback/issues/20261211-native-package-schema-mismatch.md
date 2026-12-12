# Native package schema errors hide checkout mismatches

**Status:** Open
**Systems:** Apple build and package resolution
**Severity:** P3
**Author:** External app development team (original author unrecorded)
**Date:** 2026-12-11

Build an older project with a newer checkout, then switch back to its pinned checkout while retaining the newer installed local packages. The design rename warning disappears, but the compiler reports a clipboard declaration error about the allowed values of `origin`. Reinstalling matching packages fixes it without any contract edits.

When installed local package metadata differs from the selected framework copy, name the two paths and suggest refreshing the installation.

On 2026-12-12 a contract-only build also reported the clipboard origin error with a pinned compiler and newer installed packages. Running with the matching dependencies removed it.

The same diagnostic surfaced during a fullscreen media change on 2026-12-12. Compiling the same source in a checkout with matching installed packages passed. Checking the installed package schema before the contract build would avoid attributing this to a view edit.
