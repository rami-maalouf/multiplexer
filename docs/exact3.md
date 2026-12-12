# Exact 3 migration checks

The shipping app still uses the [pinned Apple host](../patches/exact/README.md).
On 2026-12-12 the Exact 3 checkout at
[`e253bbdc93`](https://github.com/expo/exact3/tree/e253bbdc934e54f3c03ddeb2a393d134f82a2783)
could migrate all 56 Contract files. Both full iOS checks failed. No compatibility
stubs were added to Mux.

## Repeat the import check

From the Mux repository, point `EXACT3` at a separate Exact 3 checkout. Build
the tools using its pinned Rust toolchain. Choose a new destination outside both
repositories. The stage command refuses to overwrite existing work.

```sh
export EXACT3=/path/to/exact3
(cd "$EXACT3" && cargo build --locked -p contract -p exact-cli --bin contract --bin exact)
bun scripts/stage-exact3.ts "$EXACT3" /path/to/new-port
```

The command stages versioned app sources from the working tree, converts the
theme header, declares clipboard and notifications, runs the official syntax
migration, and leaves two reports in the port directory. A failed compiler or
planner exits nonzero. The directory is for porting. It excludes the private
environment, SDK binaries, old host projects, and signing assets.

| Check | Result at the tested revision |
|---|---|
| `contract-ios.json` | Six imports across media capture, camera, speech recognition, recording and in-app browser lack standard modules. Eight more refer to unavailable clipboard and notification exports. |
| `exact-ios.json` | The iOS planner refuses the first missing import before emitting a bundle. |
| Apple integration | The native view context exposes scheduling. Mux also needs session isolation, data and cache directories, change notifications and the asynchronous Matrix bridge. Validate those and the SDK linkage before trying a login. |
| Desktop | The beta checkout does not include the production macOS app host. Keep the existing Mac build usable. |

## Native comparison

A separate simulator build imported the migrated `BottomBar` against 30
synthetic rows. The Contract compiler accepted the screen. Apple admission
rejected the gradients, layout transition and computed symbol sizes. With
those simplified, two successful builds displayed runtime errors for popover
commands and menu radio items. A dialog with regular buttons launched and
scrolled through four interruptions. It lacked the original menu layout and
glass styling. This exercised scrolling and a menu on Exact 3 only.

## Before changing the default

1. Pass both full checks with every feature present. Build and launch iOS with
   the real MatrixCore module and matching app group, storage and Keychain services.
2. On designated test accounts, verify session restore, offline cached inbox and
   transcript, live arrivals, pagination, read receipts, row actions, search,
   sheets, profiles, attachments, recording, composer focus and notification routing.
3. Repeat foreground interruption tests on a physical phone. Check that the first
   vertical drag moves an interior row without navigation, the sheet scrolls after
   expansion, and a partially read conversation stays in place through refresh.
4. Check light, dark, largest text, the Mac build and signed distribution separately.
