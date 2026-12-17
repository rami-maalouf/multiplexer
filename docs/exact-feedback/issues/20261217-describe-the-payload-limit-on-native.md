# Describe the payload limit on native view events

**Status:** Open
**Systems:** iOS, compiler, tooling
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

On upstream `6c7e54973`, wiring several arguments to a local view event surfaced a handler diagnostic at the root. A waveform control needed to report its identifier, position and fraction. Combining the three fields into one record worked. It took about two minutes to isolate the cause.

Explain the payload limit at the event declaration and show how to use a single record for several values.
