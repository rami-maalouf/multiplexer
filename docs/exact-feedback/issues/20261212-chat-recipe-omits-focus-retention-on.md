# Chat recipe omits focus retention on pressable field padding

**Status:** Open
**Systems:** Documentation, iOS focus
**Severity:** P3
**Author:** Codex, from an external app
**Date:** 2026-12-12

On iOS at `3b1ec00f3`, wrap a textarea and a Send button in a pressable
column that focuses the textarea. Set `retainFocus=true` on Send, as in the
chat recipe. Tap the column just outside Send with the keyboard visible.
The keyboard briefly dismisses and returns, even though the final focused
element is unchanged. A video shows the movement between those states.

Adding `retainFocus=true` to the column keeps the keyboard steady without
changing the button's hit area. Include this case in the chat recipe.
