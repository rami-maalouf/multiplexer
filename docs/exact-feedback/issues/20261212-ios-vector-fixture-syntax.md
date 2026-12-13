# The iOS vector comparison constructs obsolete Contract blocks

**Status:** Open
**Systems:** Contract, Apple tests
**Severity:** P3
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Reproduction

At Exact 3 revision `30cc576c`, run
`cargo test --locked -p exact-apple-tool --test vectors argument_fixture_has_an_executed_scene_reference`.
The test stops before a simulator is needed.

`fixture hook "  view\n    svg": expected one anchor, got 0`

## Evidence

The shared icon in `vector/tests/arguments/app.contract` uses `view:`.
The generator in `apple/tool/tests/vectors/arguments.rs` looks for `view`
followed immediately by a newline. It also writes the older component,
action, view and container syntax for the app and the comparison page.

## Local verification

The same failure occurred on a clean copy of `30cc576c`. Changing only
the six lines that build those blocks made all six regular vector tests
pass, including the comparison with 8 and 64 icons. The separate change
also passed all seven checks selected by the gate. The two simulator
checks require iOS 26.5, which was unavailable on this machine.

In a separate integration using the installed iOS 27.2 runtime, the
eight icons matched the Chrome reference in all 64 comparisons across
both appearances, screen scales and build modes. The change also let
the 8 and 64 icon cases run through UIKit. The separate
[device archive issue](20261213-ios-vector-archive.md) reproduces with
the original fixture and its correction.

## What would help

Run the existing fixture test when migrating the Contract grammar. Include
generated test inputs alongside tracked Contract files.
