# The upstream Apple source counts exceed the recorded limits

**Status:** Open
**Systems:** Apple tests
**Severity:** P3
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Reproduction

Run `cargo test --locked -p exact-apple-session --test source_contract applier_and_swift_stay_within_their_ceilings`.
The test counts all files in `apple/swift`, then counts the view applier
separately using the list in `apple/applier_scope.rs`.

## Evidence

| Source | Applier | All Swift files in that directory |
| --- | ---: | ---: |
| Limits in all three upstream revisions | 9,500 | 15,000 |
| `30cc576c` with field focus | 9,777 | 15,156 |
| `afa229ba` with navigation search | 10,046 | 15,425 |
| `864c60c7` with detail search | 10,320 | 15,699 |

The separate integration at `215708a5` had the same totals as `afa229ba`.
After adding the local package and launch hooks to that integration,
the test reported `applier has 10052 lines, ceiling 10000`. The earlier
local increase to 10,000 covered the field focus revision only.
The later integration at `465b6ecf` has the same source counts as
`864c60c7`. Both exceed the limits before any external app changes.

## What would help

Run the source check on changes to the counted files. When an increase
is warranted, use the documented 500-line steps, name the contributing
feature and keep the source test and table in sync.
