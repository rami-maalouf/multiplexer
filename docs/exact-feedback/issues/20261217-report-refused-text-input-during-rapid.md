# Report refused text input during rapid edits

**Status:** Open
**Systems:** iOS, input, events
**Severity:** P1
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `6c7e54973`.

Focus a controlled growing textarea in the iOS development build. Send 114 ASCII characters as individual key presses using AXe 2.3.0 in one call, about 6 ms per key. Wait eight seconds and compare the editor value with the requested text before pressing send.

One run retained 32 characters and logged 82 occurrences of `post shown QueueFull`. Other runs logged `native input QueueFull` or retained the complete text. Sending six characters at a time with 150 ms pauses preserved the entire draft and sent message in four consecutive runs. This reproduces an automation stress case. The threshold for ordinary keyboard input is unknown.

Preserve the latest unsent edit when the queue fills, including its field identity and composition state. A pending draft should never silently revert to an older value or carry into a different field. A test should verify the exact editor and model values after the queue drains.

Further evidence on 2026-12-17. A synchronous native test consistently refused edit 17. A local fix lets displayed edits and their following captured inputs use additional bounded space in the existing queue. Tests cover 114 handler calls in order, a press and Return between edits, a resize after 16 non-text inputs, stale ownership, password masking across a reveal action, and the count and byte limits. A separate host queue tested during development let a delayed key lose its original masking. Retaining normal admission in the engine avoided that failure. This remains open on the unmodified revision.
