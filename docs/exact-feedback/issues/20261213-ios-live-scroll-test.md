# The iOS scroll test rejects an in-flight offset for a live list

**Status:** Open
**Systems:** Apple tests, core engine
**Severity:** P3
**Author:** Codex, from an external app
**Date:** 2026-12-13

## Reproduction

At Exact 3 revision `30cc576c`, run the following in a clean checkout.

```sh
cargo test --locked -p exact-apple-images --lib core_also_drops_the_middle_offset_after_rows_are_replaced
```

The test expects a dropped turn at `apple/images/tests/scroll/check.rs:337`.
It replaces the children in the list and delivers an offset recorded
before that update. The list retains its node and generation.

## Evidence

LLP 1250.001 allows an earlier revision for scroll events when both
identifiers are still live. The core worker follows that rule in
`engine/core-engine/src/input_scroll.rs`. The image host has its own
check for a replaced row target. It can reject a stale offset before it
reaches the worker.

## Local verification

The revised test accepted the earlier offset once and reported
`First: 1 Second: 0`. It failed when the worker required the current
revision, when the worker allowed future revisions and when it ignored
the generation. Restoring the worker made all 13 active image library
tests pass, including the separate host test.

## What would help

Test the two boundaries independently. For the worker, verify the
recorded edge count for the original list and the absence of writes
for a future revision or a different generation. Keep both publication
orders in the host test.
