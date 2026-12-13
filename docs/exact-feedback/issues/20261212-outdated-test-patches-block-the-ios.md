# Outdated test patches block the iOS development build

**Status:** Open
**Systems:** Apple build, development
**Severity:** P2
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Evidence

At Exact 3 revision `0d6c9046` a standalone simulator build in development
mode stopped before Swift compilation. The diagnostic was
`W1 seed patch for ImageView.swift (seeds []) expected 1 anchor match, found 0`.
The image clipping expression and the hidden navigation bar calculation had
both changed. The development tool still searched for their old source text
in `apple/tests/seed_patches.json`.

After the focus and autofocus changes through `30cc576c`, three more
expressions moved. On a separate integration at `be3ba0ba` with the two
earlier replacements, the build stopped at `presents-dialog-before-apply`
in `ApplierTake.swift`. The source check stopped at `accepts-wrong-base`
in `ApplierApply.swift`. The `field-drops-authored-focus` handler moved
from `Field.swift` to `FieldEvents.swift`.

## Reproduction

Run the development build of a standalone iOS app. For a smaller check run
`cargo test -p exact-apple-tool --lib all_retired_seeds_apply_cleanly_to_production_swift`.
Matching the image expression alone exposes the second mismatch in
`Navigation.swift`.

## Local verification

The registration test failed on the original expressions. After updating
the two anchors it applied the patches for all 240 retired seeds, together
and individually. The same simulator development build then produced a
launchable app. No changes to image clipping or keyboard layout were needed.

At upstream revision `e8285f9b` the registration test still failed on
`ImageView.swift`. With only the test table updated, the two registration
tests and `retired_swift_seeds_have_full_out_of_band_parity` passed.

On a clean copy of `30cc576c` the first failure was `accepts-wrong-base`.
Updating only the five substitutions in `apple/tests/seed_patches.json`
made both registration tests and the parity check pass again. All 240
cases still run. The production Swift files were unchanged in this check.

## What would help

Run the existing registration test whenever a Swift source named in the
table changes. Keep each substitution limited to the expression it tests.
