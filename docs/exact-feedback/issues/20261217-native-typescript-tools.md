# Document the native TypeScript tool layout for Apple builds

**Status:** Open
**Systems:** Apple host, TypeScript, docs
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

On `904e0aa8a`, finding the native TypeScript checker prerequisites took
about a minute of searching the source and a macOS proposal. The Apple
silicon setup used a directory selected by `EXACT_TS_TOOLS_DIR` containing
`bin/exact-ts-build`, the native esbuild 0.28.2 binary at `bin/esbuild` and
the native TypeScript 7.0.2 package with its libraries under `node_modules`.

Put a copyable setup command and a way to check the installed tools in
the Apple getting started guide. Include the expected path and version
when a tool is missing.
