# Warn when bundled SVG files cannot decode

**Status:** Open
**Systems:** iOS, migration, runtime
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `6c7e54973`.

Image nodes loaded a network logo through a dynamic path to a bundled SVG. The iOS build included the files, but the host called them missing and left empty spaces. Rendering the same assets to PNG restored the images. Distinguish files the native image loader cannot decode from absent files.
