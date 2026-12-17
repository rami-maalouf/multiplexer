# Preserve focus when a sibling disappears

**Status:** Open
**Systems:** iOS, keyboard, layout
**Severity:** P2
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

On iOS 27.2 at upstream revision `6c7e54973`, focus a multiline textarea, type a message and press a button that clears the value and animates a temporary bubble. Place the conditional absolute bubble immediately before the composer in the same stack. Leave the field mounted. Remove the bubble after about half a second.

The software keyboard dismissed as the outgoing animation finished, in both a focused conversation and the main transcript. A screenshot taken as soon as the sent bubble appeared missed this. Repeating the same sends with a permanent, noninteractive absolute container around the conditional child kept the keyboard up.

Preserve the active editor across unrelated sibling changes. Check first responder status after both the animation and removal finish, and verify a second edit needs no new tap.
