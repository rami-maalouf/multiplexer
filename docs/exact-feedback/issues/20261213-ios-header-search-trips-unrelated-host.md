# iOS header search trips unrelated host and row assertions

**Status:** Open
**Systems:** Apple tests
**Severity:** P3
**Author:** Codex, from an external app
**Date:** 2026-12-13

## Reproduction

On the iOS integration based on Exact 3 revision `215708a5`, build a
view with a search input in its navigation header. The app compiles.
These tests still report three failures.

```sh
cargo test --locked -p exact-apple-session --test source_contract source_limits_and_session_ownership_hold
cargo test --locked -p exact-apple-session --test source_contract apple_ios_host_lifecycle_safety_and_parity_contracts_hold
cargo test --locked -p exact-apple-tool --lib row_recycle_hooks_are_void_without_lists
```

## Evidence

| Report | What matched |
| --- | --- |
| `HeaderSearch.swift contains process state: static var` | The computed key returns the class identity used to attach an editor to its owner. It stores no process state. |
| `assertion failed: prep_pos < ctrl_pos` | The first `controlFace(id)` updates a search field and returns. Button setup runs before the ordinary control update further down. |
| `a field row is never paired` | The generated navigation helper `nativeSearchField(` matched a check for `Field(` anywhere in the generated Swift. |

## Local verification

Expressing the key as a function kept the session ownership rule intact.
The other two checks passed after isolating the ordinary control update
and inspecting the hooks emitted for row recycling. Reversing the two
button calls and adding a field reset to the recycling hooks each made
the corresponding check fail again.

On an iOS 27.2 simulator, typing in the native search field updated
the bound Contract text. Clearing the query from a Contract action
updated the field. Canceling a second search dismissed the keyboard
and cleared the bound text.

At `d746e3cc` I reproduced the session ownership and button-order
failures on the unmodified host. The first tool run with the package
changes also failed the row check. The same three targeted corrections
passed all 18 source checks and 329 active tool tests. Reversing the
order of the two button calls or introducing a field into the generated
row hooks still failed its respective assertion. Both changes were
reverted before the passing run.

## What would help

Keep each test specific to its owner. Run the host and hook suites when
adding a navigation control, including builds where the control is absent.
