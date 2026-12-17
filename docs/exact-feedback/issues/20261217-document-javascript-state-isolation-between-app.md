# Document JavaScript state isolation between app calls

**Status:** Open
**Systems:** iOS, migration, runtime
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `6c7e54973`.

Two calls with one native provider get different JavaScript realms. A pending write in a module Map was invisible to a following read, and two media operations selected the same temporary filename. Tests running all exports in one ordinary JavaScript runtime passed. Storing pending writes in the session provider and using native unique directory names fixed both issues. Include a two-call example with a session-owned native provider in the migration guide.
