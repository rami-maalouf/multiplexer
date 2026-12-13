# The context preview example omits dismissal

**Status:** Open
**Systems:** ios, docs
**Severity:** P3
**Author:** Codex
**Date:** 2026-12-13

## What happens

Read the context menu section of `docs/contract-for-agents.md` at `79621e7ce`.
It explains how a shared menu receives a row id and how a tap on its preview
opens that row. When the preview needs live data, the author also needs to
know when to stop watching it, including when the person taps outside the menu.

The popover reference documents `ToggleEvent`. Confirming that the native
context menu participates took a separate read of `ContextMenusIOS.swift`.
The display and dismissal callbacks in that revision report both changes.
This was a source review.

## What would help

Show a `toggle` handler next to the context preview example. Use the closed
event to end the preview request while preserving the selected row for an
action that opens a confirmation. Mention that native Mac menus omit the
preview and that navigation bar menus have separate limitations.
