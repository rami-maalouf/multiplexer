# a build error asks for a rename when the app targets an older framework

**Status:** Open
**Systems:** exact.mjs, build preflight
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-07

## What happens

An app built against a pinned integration still uses the older brand manifest name. When its relative launcher path resolves to a newer checkout, an iOS build stops at `rename app.tamber to app.forma`. The error does not identify the source-version mismatch. The same `ios --no-install --json` command fails on the older revision with `ios: unknown flag --json`. Its native build accepts `--no-install` alone and prints the app path in prose.

Reproducing the pinned framework in a separate workspace avoided a source migration and produced a baseline build. About three minutes of diagnosis, plus a cold build.

## What would help

Include the resolved framework revision and the app's recorded integration revision in the preflight mismatch error, when available. Let the user choose to restore the pinned checkout or migrate the project. On revisions that offer machine-readable output, keep artifact paths in the structured result.

## Evidence

The rename came from framework `27938fbdb`. The flag refusal and successful prose-only build came from `94b8671f70` with the pinned integration patch.
