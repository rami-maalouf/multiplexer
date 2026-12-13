# The iOS build rejects a sheet height after the plan passes

**Status:** Open
**Systems:** Apple build, navigation, migration
**Severity:** P3
**Author:** Codex, from an external app
**Date:** 2026-12-13

## Reproduction

On unmodified Exact 3 at `790fcb33`, start with a stack that renders its
entries in a loop. On a secondary route set `navigationPresentation="modal"`
and `navigationDetent="medium large"` on the column with the route key.

`contract check app.contract --json` reports no diagnostics.
`exact build ios --plan --sdk simulator --json` passes. The development
core simulator build then refuses the plan with
`implement missing format-7 constructs: {"prop.navigationDetent": 1}`.
The same thing happens with just `medium` and with all glass styling removed.
Removing only the height attribute permits the build.

## Working migration

Use an outlet, declare the child as
`choose "/choose" modal Choose detents="medium,large"` and put the content
in the child component. The generated Swift included both heights. On iOS
27.2 a glass button presented the medium sheet. Done returned to the parent.

## What would help

Point to the route declaration syntax in the iOS diagnostic. A migration
warning at the source attribute would save the build round trip.
