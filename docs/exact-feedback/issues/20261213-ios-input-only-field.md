# An iOS input without focus listeners fails to compile

**Status:** Open
**Systems:** Apple build, field events
**Severity:** P2
**Author:** Codex, from an external app
**Date:** 2026-12-13

## Reproduction

On a clean copy of Exact 3 at `d746e3cc` with Xcode 27.2, build the
repository's Notes sample. No native view or external module is needed.

```sh
cargo run --locked -p exact-apple-tool -- prebuild simulator
cargo run --locked -p exact-apple-tool -- build simulator --app notes
```

## Evidence

The release build stopped at `Field.swift` lines 146, 336 and 347
with `cannot find 'SceneNativeEvent' in scope`. The sample binds its
value and handles input. It has no focus or blur listener. The build
selects the captured input path without the native event type, but
Swift still tries to compile the calls for focus and blur.

The development build for `fixtures::applier_fixtures` failed at the
same calls once the independent test substitutions were updated. This
failure also prevents testing other controls that use the Notes host.

## Small reproduction

This app failed in release too. Adding a placeholder to the field made
the failure disappear, so an example with a styled field can miss it.

```text
component App:
  state title = ""
  action edit(value: string):
    title = value
  view:
    column padding=24 gap=12:
      text "New note"
      input value=title input=edit aria-label="Title" testId="title"
      text `Saved title: ${title}`
```

The local change compiles focus and blur calls for Canvas and for
captured fields with a field policy. After the change, Notes and the
minimal app both built. On iPhone 17 Pro with iOS 27.2, typing Ferry
into the unstyled field immediately updated the saved title. The
same value remained visible after switching to dark appearance.

The local branch `fix/ios-input-only` at `f2d0bbf4` also passed the
single-line and multiline checks both with and without focus and blur
handlers. Moving from the first field to the second and back counted
three focus events and two blurs. Both text values were preserved.

## What would help

Keep the focus paths for plans with focus or blur handlers and for
Canvas. Compile and link a plain bound input as well as a field with
listeners. The source selection test alone passes without compiling
the affected Swift file.
