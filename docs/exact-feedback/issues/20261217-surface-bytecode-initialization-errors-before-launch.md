# Surface bytecode initialization errors before launch

**Status:** Open
**Systems:** iOS, migration, runtime
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `6c7e54973`.

The iOS app linked with all source checks passing. Every data source then failed before invocation. The error view could only offer a retry. Replaying the installed plan and bytecode in IbexAppCarrier reported an unknown Unicode property for Emoji_Presentation. Expanding the emoji properties into equivalent Unicode ranges at build time restored startup. Try evaluating the module once during the development build and include the underlying runtime error when a call fails.
