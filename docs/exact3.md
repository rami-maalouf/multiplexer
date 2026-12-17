# Running Mux on current Exact

Expo moved Exact 3 to [expo/exact](https://github.com/expo/exact). On 2026-12-17
we built upstream [6c7e54973](https://github.com/expo/exact/tree/6c7e54973a4256d6b2686857aea2c661113bb969).
It contains the former Exact 3 tip `91afbe0b4`. Exact 2 has a separate history.
Keep its [pinned host](../patches/exact/README.md) for the shipping iPhone and Mac
apps, including build 18. See [Expo's migration guide](https://github.com/expo/exact/blob/6c7e54973a4256d6b2686857aea2c661113bb969/docs/site/pages/migrate.md).

The [original screens](../scripts/exact3/original.ts) compile after compatibility
changes in a staging directory. The iOS host accepts the complete app, including its
original multiline composer, bubble layout and reply logic. Use the
[original build](#check-the-original-screens) to evaluate the upgrade.

The [iPhone preview](../apps/mux3/app.contract) builds
against an unmodified checkout and opens a working sample inbox. It continues
the [earlier native experiment](https://github.com/rami-maalouf/multiplexer/tree/c161de59bb024043d478170e646cf4f81308b523/apps/mux3).
Exact manages navigation between the inbox, chat and settings. SwiftUI and
UIKit implement the screens and use the same MatrixCore sources as the main app.
Its input uses UITextView, and its glass controls, header and spacing follow
build 18. The preview imports the shipping sample chats, adding reply references,
read markers and the full composer to exercise the main conversation and focused
replies without signing in. These screens are still separately implemented.

## Build the iPhone port

Use an Apple silicon Mac with Xcode, an iOS simulator, Bun and Rust through
rustup. Run the following from the repository root with a fresh checkout path.

```sh
export EXACT_ROOT="$PWD/../exact/current"
git clone https://github.com/expo/exact.git "$EXACT_ROOT"
(
  cd "$EXACT_ROOT" &&
  git checkout --detach 6c7e54973a4256d6b2686857aea2c661113bb969 &&
  bun install --frozen-lockfile &&
  CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0 cargo build --locked --bin contract --bin exact --bin exact-apple-tool --bin exact-ts-build
)
./scripts/setup-matrix-sdk.sh
./scripts/build-mux3.sh simulator
./scripts/test-mux3.sh
bun test scripts/stage-exact3.test.ts scripts/exact3/package.test.ts
```

Use a dedicated booted iPhone simulator. Set `SIMULATOR` to its UDID.

```sh
xcrun simctl install "$SIMULATOR" research/mux3/Mux.app
xcrun simctl launch --terminate-running-process "$SIMULATOR" org.exact.skeleton.mux3-core.development
```

From the signed-out screen, choose **Explore sample inbox**. Open Maya Chen
and tap **2 Replies** or an outlined reference. Send a multiline reply, then
close the exchange. With the keyboard open, the newest reply and its delivery
label should be visible in both places. The sample data stays local.
For the automated version run `bun scripts/exact3/smoke.ts "$SIMULATOR"` from
the signed-out screen with AXe 2.3.0 on PATH or its absolute path in `AXE`.

`./scripts/build-mux3.sh device` produces an unsigned arm64 development app at
`research/mux3/device/Mux.app`. Its identifier is
`com.ramimaalouf.multiplexer.exact3`. The port uses separate stores and a
separate Keychain service. It has no shipping App Group or notification
service extension. Use the main app's existing distribution path for testers.

The builder stages Swift modules for the selected SDK under
`modules/apple/Frameworks`, including the pinned Matrix bindings, FFI and
MatrixCore. It uses the upstream Apple tool directly. It validates the host
identity and deployment target, adds local network artwork, reaction data,
icons and permission descriptions, and signs the simulator copy. The host
provides a development skeleton. Build reports and library caches stay under
`research/mux3/{simulator,device}`.

## Check the original screens

On Apple silicon, prepare the TypeScript compiler, libraries and native esbuild
binary. Use the same checkout and Rust tools as above.

The original screens build on stock `6c7e54973`. For the rapid typing fix,
apply the [native input patch](../patches/exact/current-ios-typing.patch) in
that isolated checkout before building the app. Skip this step to reproduce
the original failure. Keep the shipping Exact 2 checkout separate.

```sh
git -C "$EXACT_ROOT" apply --check "$PWD/patches/exact/current-ios-typing.patch"
git -C "$EXACT_ROOT" apply "$PWD/patches/exact/current-ios-typing.patch"
(
  cd "$EXACT_ROOT" &&
  RUSTFLAGS="--cfg exact_native" cargo test --locked -p exact-apple-inputs --lib &&
  RUSTFLAGS="--cfg exact_native" cargo test --locked -p exact-core-engine --test contract
)
```

```sh
export EXACT_TS_TOOLS_DIR="$(mktemp -d)"
(
  cd "$EXACT_TS_TOOLS_DIR" &&
  echo '{"private":true}' > package.json &&
  bun add --exact esbuild@0.28.2 typescript@7.0.2 &&
  mkdir bin &&
  cp node_modules/@esbuild/darwin-arm64/bin/esbuild bin/ &&
  cp "$EXACT_ROOT/target/debug/exact-ts-build" bin/
)
bun test scripts/exact3
stage="$(mktemp -d)/original"
bun scripts/exact3/original.ts "$EXACT_ROOT" "$stage"
```

This stages the tracked working tree, migrates all 63 contracts and adapts
record updates, key events, action ordering and native APIs. The original chat
and composer use the existing data logic through 91 typed exports. Tests
replace the native boundary and exercise the inbox, composer, pending sends,
voice replies and transcript storage. They require both environment variables.

To build the original screens with the Apple host and MatrixCore, keep the
environment variables above and run the following from the repository root.

```sh
./scripts/build-mux3.sh simulator original
xcrun simctl install "$SIMULATOR" research/mux3/original/Mux.app
xcrun simctl launch --terminate-running-process "$SIMULATOR" org.exact.skeleton.mux-original-core.development
bun scripts/exact3/smoke.ts "$SIMULATOR" original
./scripts/build-mux3.sh device original
```

The original build has its own app ID, URL scheme, Keychain service and
container. It omits the shipping extension, App Group, Observe setup,
feedback form and GIF key. Keep it local. Only use the sample or the approved
test accounts. The device output in `research/mux3/original/device/Mux.app`
is unsigned. Compiler, host, plan and build reports are under
`research/mux3/original/{simulator,device}`.

The 73 iOS errors reproduced on `6c7e54973` before the compatibility changes.
The [adapters](../scripts/exact3/) run on a fresh copy. They keep the original
screens and replace unavailable behavior in a few places.

- The keyboard resizes the page. The original text area grows with its input.
  Native views report dimensions and unread-row visibility. A paste delegate
  handles attachments while leaving ordinary text to the editor. A permanent
  overlay holds the temporary outgoing bubble so the composer retains keyboard
  focus when the animation ends. The first clock update runs on mount, and
  text and voice sends read the current time to avoid flashing an incorrect
  date divider while delivery is pending.
- Local providers use AVPlayer for voice notes, UIKit for photo and document
  selection and native material for fades. The upload indicator uses a native
  progress ring. Grouped buttons declare their disabled colors explicitly.
- The scheduler edits one local timestamp with two controls. Menus use sheets,
  and picture editors push onto the navigation stack so the system picker
  can present. Some zoom transitions, wrapping around links, animation pivots
  and the reply fade differ from the previous host.

The smoke test uses AXe on a dedicated signed-out simulator. It opens the
sample inbox, types a multiline draft in six-character groups and verifies
the entire sent text above the cleared field. The sample contains no live
delivery states. Full chat and focused reply checks use separate synthetic data.

To reproduce [lost input during very fast typing](exact-feedback/issues/20261217-report-refused-text-input-during-rapid.md),
relaunch at the signed-out welcome screen and run
`bun scripts/exact3/smoke.ts "$SIMULATOR" original --burst`. This sends
the same keys without pauses. The test stops before sending if the draft is
incomplete. The unmodified host refused the 17th edit in a synchronous test.
The patch keeps captured native edits and subsequent captured actions in the
same queue, preserving timestamps, ownership and secure input handling. The
usual 16-input limit remains for unrelated traffic. Extra space for editing is
bounded at 512 queued inputs and 1 MiB of payloads. Larger bursts can still be
refused. This is a local patch and has not been merged upstream.

## Verify the full chat without a live account

The `offline` variant runs the original screens and session logic with a
simulated peer. The simulator-only build replaces account restoration and SDK
requests in its temporary copy. Its name, container and Keychain service are
separate. Relaunch it for a fresh timeline before each run.

```sh
./scripts/build-mux3.sh simulator offline
xcrun simctl install "$SIMULATOR" research/mux3/offline/Mux.app
xcrun simctl launch --terminate-running-process "$SIMULATOR" org.exact.skeleton.mux-offline.development
bun scripts/exact3/offline/smoke.ts "$SIMULATOR" --burst
```

Use the software keyboard to check focus. The driver sends a multiline reply,
reopens the exchange from its reference, jumps to the original and sends a
follow-up. It checks the receipt positions and keyboard after the animations,
then triggers typing and an incoming message. Omit `--burst` for paced typing.
The peer responds to local simulator notifications. This checks the UI and
delivery state handling without exercising a real server, push or the SDK.

## Native data lifetime

The native JavaScript runtime starts a fresh realm for every data call.
The Matrix session owns pending text and voice writes until it sees their
presentation IDs. It also supplies unique media paths and tracks snapshot
reads. The build expands the emoji properties that the runtime cannot parse
and packages PNG copies of the network logos. A simulator run is important
because the source and host checks alone missed both runtime failures.

## Reproduce the baseline without the adapters

With the tools above, use a new output directory outside the repository.

```sh
bun scripts/stage-exact3.ts "$EXACT_ROOT" "$(mktemp -d)/port"
```

This stages only tracked inputs, converts the theme header, declares clipboard
and notifications, grants clipboard writes and runs `contract migrate` for
each of 63 contracts. It leaves the shipping tree, keys, SDK and profiles
alone. The command exits nonzero when a source check or plan fails. For each
target it writes a compiler report, a full check and a host plan.

| Check | Result after automated migration |
| --- | --- |
| Contract compiler, iOS and macOS | 14 errors per target. Six import sites use unavailable media capture, camera, recording, speech recognition or in-app browser modules. The clipboard item shape and seven notification exports are also missing. |
| Exact source checks | Both stop at the first missing import. |
| Host planning | The iOS plan fails. The macOS plan succeeds before checking those sources. |

The port uses native media controls, the current clipboard action and a local
notification delegate. Its behavior cannot establish that the original
contracts work. In particular, a reminder tap delivered only to scene
connection options has no documented handoff to the native module.

## Before changing the default

Verify live messaging, sign-in, recovery, drafts across relaunch, typing,
delivery and read receipts with designated test accounts. Compare the port to
build 18 on a signed phone for touch handling, send motion, microphone and
camera behavior. Check push, cold reminder launches, storage migration,
sharing and signed distribution separately. The Mac app still needs a
working port. Keep build 18 available until those checks pass.
