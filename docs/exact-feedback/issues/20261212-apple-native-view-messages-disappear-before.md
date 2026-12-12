# Apple native view messages disappear before Contract handles them

**Status:** Open
**Systems:** Apple host
**Severity:** P2
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Evidence

Exact 3 at `79621c62`. Wire a native button to events.message and bind message to a Contract action. The button received the tap, but the destination did not open. Replacing the action body with a constant string assignment also produced no change. Sending a change event with the same string instead triggered the action and navigation. The input dispatch in engine/core-engine/src/input.rs handles Message. The captured native input list in submit.rs omits it. The observation is specific to the tested route and host.

## What would help

Include a round-trip test from a native control through Contract to a changed visible label for each public event type.
