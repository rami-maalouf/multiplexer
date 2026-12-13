# Six empty native side tables stop scene snapshot tests

**Status:** Open
**Systems:** Scene, Apple tests
**Severity:** P3
**Author:** Codex, from an external app
**Date:** 2026-12-13

## Reproduction

At Exact 3 revision `30cc576c`, the default scene snapshot tests pass.
Run the same suite with the native rows selected.

```sh
export RUSTFLAGS="--cfg exact_native --cfg exact_typography --cfg exact_scene_admission --cfg exact_vectors --cfg exact_vector_images --cfg exact_canvas_images"
cargo test --locked -p exact-scene-images --lib
```

Four checks stop at `scene/src/apply_tests.rs:127` before they exercise
their intended failure conditions.

## Evidence

The fixture requires at least one populated row in every selected
side table. The native variant leaves six empty, including
`NativeViewData`, `Transform`, `MenuCommand`, `FieldInsets`,
`WebViewSource` and `AdvisoryTitle`.

## Local verification

Filling the six rows in the fixture made all 31 active checks pass
in the native image catalogue. The default catalogues passed 40
core and 27 image-scene checks. The completeness assertion stays
in place and production code is unchanged.

One separate core check on `30cc576c` expects an AppKit WebView that
its scene table does not yet declare. Repeating with the table already
on main at `d746e3cc` passed 44 native core and 31 image-scene checks.

## What would help

Supply the six rows in the native fixture and run the snapshot
checks with and without native support. Keep the assertion that
identifies an empty table by name.
