# Running Mux on current Exact

Expo moved Exact 3 to [expo/exact](https://github.com/expo/exact). On 2026-12-17
we built upstream [904e0aa8a](https://github.com/expo/exact/tree/904e0aa8a629f69436b97e29dfacd24c43322aaf).
It contains the former Exact 3 tip `91afbe0b4`. Exact 2 has a separate history.
Keep its [pinned host](../patches/exact/README.md) for the shipping iPhone and Mac
apps, including build 18. See [Expo's migration guide](https://github.com/expo/exact/blob/904e0aa8a629f69436b97e29dfacd24c43322aaf/docs/site/pages/migrate.md).

The [original screens](../scripts/exact3/original.ts) compile after compatibility
changes in a staging directory. The iOS host rejects the result before launch.
This is the path to test for a framework-only upgrade.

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
  git checkout --detach 904e0aa8a629f69436b97e29dfacd24c43322aaf &&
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

The diagnostic copy has its own app ID and Keychain service. It omits the
shipping extension, App Group, Observe setup, feedback form and GIF key. Do
not distribute it. On `904e0aa8a` the source report `contract-ios.json` is
empty and `host-ios.json` has 73 errors, including repeated findings for
SVG properties. The command deliberately exits nonzero. Examples include
the keyboard toolbar, paste events, menu roles, layout transitions and audio.
The following independent native build also stops on the date-time picker
and unsupported styles.

```sh
"$EXACT_ROOT/target/debug/exact-apple-tool" build simulator --app "$stage/app.contract" development core
```

After host support lands, the next step is to supply MatrixCore, MatrixRustSDK
and MatrixSDKFFI under `modules/matrix/ios/Frameworks/<sdk>` and verify native
linking, module behavior and the original UI on the simulator.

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
