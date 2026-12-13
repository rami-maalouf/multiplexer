# Mux on Exact 3 for iPhone

The [experiment](../apps/mux3/app.contract) runs on the local Exact 3 branch
`feat/ios-package-calls` at `accba8f9`, based on [Expo's 0d6c9046](https://github.com/expo/exact3/tree/0d6c904621e86268b574fd568be8a292511918ec).
It has separate app identifiers, a separate Keychain entry and its own Matrix stores.
Build 16 and the Mac app still use the [pinned Exact 2 host](../patches/exact/README.md).

## Try it

With the local simulator kit, unzip `mux3-simulator.zip`, keep the folder together
and open **Launch Mux 3.command**. The kit includes the simulator bundle and
launcher. It requires Xcode with an iPhone 17 Pro simulator runtime and Bun.

From the Mux worktree on `experiment/exact3-parity`, run the following on an Apple silicon Mac.
The launcher reuses a built app. The [build steps](#build-from-source) are needed on a fresh checkout.

```sh
./scripts/run-mux3.sh
```

This selects or creates an iPhone 17 Pro named **Mux Exact 3 Parity**. Device Hub
or Simulator opens the phone. Choose **Explore sample inbox** to try it without
an account. Open Maya Chen, swipe a message right to reply, hold a bubble to
react or copy text, or tap the name for chat info. Tap the inbox title to find Settings and
leave the preview. Sample messages disappear on relaunch.

To attach a copied photo or file, hold **Message** and choose **Paste**.
Review the recipient, preview and caption before sending. Cancel keeps your
original draft. Paste one attachment at a time. Text and web links go into
the message. If the source shares only a file path, tap **+** and use
**Choose file** to select it in Files.

Use **Sign in with Matrix** for a designated test account. The homeserver and
password go to the Matrix login flow. Use HTTPS outside the loopback test.
Every fresh install can create another Matrix device. Sign out in Settings when done.
This removes the server session and clears local stores on success. Forgetting an
unavailable session clears the device only.

For an account with an existing key backup, open **Settings** from the inbox
menu. When **Key backup** says **Needs your key**, enter the saved recovery
key and tap **Restore** or press **Done** on the keyboard. The key field
clears on submission. The app uses MatrixCore to open the existing backup.
Locked messages have a lock icon. Their actions appear once the message is readable.

If you previously denied access, choose **Open Settings** from the blocked
action. If iOS opens the Settings home screen, find **Mux 3** under **Apps**
or in the main list on iOS 17. Return to Mux to try the action again. For
contacts, also enable **Use names from Contacts** in Mux. You can still
attach an audio file with the microphone off. Reminders stay in the inbox
when alerts are off.

`./scripts/run-mux3.sh --build` rebuilds first. An explicit simulator UDID selects
that phone. `--headless` suppresses the window. For a separate CoreSimulator set,
set `MUX3_SIMULATOR_SET` to its existing directory. That mode is always headless.

## What runs where

[Contract](../apps/mux3/app.contract) owns the route stack for the inbox, chat
and settings. [MuxModule](../apps/mux3/modules/apple/MuxModule.swift) mounts
SwiftUI inside each native view, including back navigation and session teardown.
The module passes opaque route tokens through Exact's native message events. Matrix
room IDs and message text stay out of route URLs. The screens call the existing
[MatrixCore](../matrix-core/Sources/MatrixCore) API. The Matrix SDK handles sync,
encryption and the actual send queue.

Long-press a message to copy its text, including after an offline restart.
Chat info can also copy the Matrix ID. Both use the Contract command
`writeText` through the iOS clipboard package. The manifest grants write
access only. The thread reserves an empty event for Back. Every nonempty
string, including `back`, is literal clipboard text.

Chat info also offers **Remind me**. Mux schedules a generic notification
after the user agrees. The `notifications.deliver` grant lets Exact pass the
opening local notification identifier to the new module once. A running app
uses the iOS notification delegate. Mux checks the identifier against the
restored session and inbox before it opens a conversation. The banner and
identifier contain no chat name, room ID or message body.
An explicit tap takes priority over the saved screen. From Settings it
opens the chat directly. Back leads to the inbox. An ordinary launch still
restores the saved chat and draft.

On a photo, **Copy Photo** puts a PNG on the clipboard. **Copy Caption**
appears when the message has text. The [iOS code](../apps/mux3/modules/apple/ClipboardPhoto.swift)
loads the full image, applies its orientation and strips metadata. The copy
fits within 2,048 pixels per side and 2,000,000 bytes. Contract accepts
strings here, so the image bytes stay in Swift. Backgrounding cancels a pending copy.

The [composer](../apps/mux3/modules/apple/ComposerField.swift) checks the
advertised formats for the system edit menu. Only a paste supplies the
item provider. The [attachment code](../apps/mux3/modules/apple/AttachmentDraft.swift)
copies its temporary file into the same review flow as the picker. It
never follows a pasted file path. Editing a message or reading an offline
chat leaves attachment paste unavailable.

The original 56 Contract files have a [separate migration check](#direct-import-of-the-shipping-app).
That path still fails with 14 diagnostics on the upstream revision. These screens
use iOS APIs for the missing capabilities. The experiment measures how much of
the iPhone workflow can run on the new host. It cannot establish that Exact 3's
own list recognizers fix the production scroll issue, or that the TypeScript
and Contract app can move across unchanged.

## Build from source

Tested with Apple silicon, Xcode 27.2, the iOS 27.2 simulator, Bun and Rust
1.100.1. The deployment target is iOS 17. Reserve several GB for the simulator,
build cache and tools. Use a separate checkout at the revision above and its
pinned toolchain. The build looks for `../exact3-ios` beside the Mux checkout.
An explicit `EXACT3` takes precedence.

If you have the local `research/mux3/exact3-ios.patch` instead of the framework
branch, start with a clean Exact 3 checkout at `0d6c9046`. From the Mux directory,
apply it once to that checkout. The resulting source tree should match the
tested branch, including the Apple archive integration.

```sh
export EXACT3=/path/to/exact3
git -C "$EXACT3" apply --check "$PWD/research/mux3/exact3-ios.patch"
git -C "$EXACT3" apply "$PWD/research/mux3/exact3-ios.patch"
```

Build the local tools and the two app bundles with the following commands.

```sh
export EXACT3=/path/to/exact3
(
  cd "$EXACT3" || exit 1
  export CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0
  cargo build --locked -p contract -p exact-cli --bin contract --bin exact
  cargo build --locked -p exact-apple-tool
)
./scripts/build-mux3.sh simulator
./scripts/run-mux3.sh
./scripts/build-mux3.sh device
./scripts/package-mux3.sh
```

| Output under `research/mux3` | Purpose |
| --- | --- |
| `Mux.app` | Ad hoc signed arm64 simulator build, `org.exact.skeleton.mux3-core.development`. |
| `device/Mux.app` | Unsigned arm64 device build, `com.ramimaalouf.multiplexer.exact3`. A provisioning profile and signature are required to install on an iPhone. |
| `mux3-simulator.zip` | Portable simulator kit with a launcher. |
| `mux3-iphone-unsigned.zip` | The unsigned device app only. This is not an installable IPA. |
| `exact3-ios.patch` | Optional local framework changes relative to `0d6c9046`. The app build does not create or apply this file. |
| `exact3-ios-after-794.patch` | Alternative for [PR 794 at 0e232319](https://github.com/expo/exact3/pull/794/commits/0e2323191ef74be616ff3713ef0e7a3cba1d5c9f) only. Apply one patch, never both. |
| `simulator/`, `device/` | Per-platform static libraries and JSON plan and build reports. |

The [build script](../scripts/build-mux3.sh) uses the repository's checksum-verified
Matrix SDK 26.10.27 setup when the binary is absent. It compiles the SDK bindings
and MatrixCore separately. A [scoped xcrun wrapper](../scripts/exact3/xcrun) supplies
the Matrix libraries, phone contacts helper and photo viewer to the final
Swift invocation containing MuxModule. This keeps the third-party link
inputs in Mux until Exact supports external native packages. The build
reuses network marks, the app icon and the reaction catalog.

The [iOS manifest](../apps/mux3/app.json) sets the Swift deployment target,
device family, status bar and four permission explanations. The script
checks these settings before signing. It still packages the name, icon,
URL scheme and separate device identifier.
The [upstream iOS message fix](https://github.com/expo/exact3/pull/710)
lets the native views expose their controls directly and pass route messages to Contract.

### Framework checks

Applying the patch to the pinned revision produced the same Git tree as
`accba8f9`. The Exact gate passed 100 units using an extended build and
run budget. It reported 16 skips and five timing overruns. The separate
Apple suites passed 325 tool, 34 session and 11 bundle tests. At the same
iOS 16 deployment target, the Hello executable and bundle matched the
upstream sizes. Honoring Hello's declared iOS 17 minimum added 1,328 bytes.

The upstream Apple view applier already measured 9,688 lines against a
9,500-line limit. The local branch measures 9,694 and takes the documented
500-line step to 10,000. The total Swift limit stays at 15,000. Two
[development test patches](exact-feedback/issues/20261212-outdated-test-patches-block-the-ios.md)
were realigned with the upstream image and keyboard changes.

The spoken app names in PR 794 touch five of the same files. The alternative
patch keeps that revision's spoken names and reads the deployment target
and device family from the same manifest. A separate simulator build
retained the alternative name, pronunciation hint, iOS 17 target, iPhone
family, status bar choice and camera explanation. Only the main patch
went into the Mux kits.

### Two small fixes for review

The local `research/mux3/review/` directory contains two independent diffs.
Both are already included in each full framework patch. Use these smaller
files only on an unpatched checkout. Each was tested separately against
[upstream e8285f9b](https://github.com/expo/exact3/tree/e8285f9b0ab2ccda871a131cdf568ee082c15011).

Start with `ios-development-seeds.patch`. The development builder could
no longer find the image clipping and navigation bar expressions it needed
to instrument. This patch updates only `apple/tests/seed_patches.json`.
The test failed on the original image expression. Both registration tests
and the check for all 240 retired cases passed after the change.

`apple-ipv6-loopback.patch` changes only the Apple image loader. The
transport check rejected `http://[::1]/a` when Foundation kept the brackets
in the parsed host. It passed with the loopback comparison corrected.

To repeat each check, run its command from the clean checkout, apply the
corresponding patch with `git apply`, and repeat the same command.

```sh
cargo test --locked -p exact-apple-tool --lib seed_patches
cargo test --locked -p exact-apple-session --test source_contract apple_off_main_lookup_scroll_priority_backoff_and_transport_invariants_hold_1240_005
```

## Repeat the checks

```sh
./scripts/test-mux3.sh
bun scripts/exact3/smoke.ts
bun scripts/exact3/smoke.ts --reminders
bun scripts/exact3/smoke.ts --recovery
bun scripts/exact3/smoke.ts --permissions
bun scripts/exact3/smoke.ts --paste
```

The model tests run locally. The [iOS test](../scripts/exact3/smoke.ts) uses a
new simulator in its own device set, two Mux installs, a small [paste receiver](../apps/mux3/tests/PasteCheck.swift) and a disposable
[Synapse homeserver](../scripts/exact3/fixture.ts) bound only to loopback.
It requires a simulator build, an available iPhone 17 Pro runtime, Bun and uv.
First use downloads the pinned driver and Python packages. For a larger scratch
volume, set `MUX3_TEST_TMPDIR` to an existing directory. The test generates its
own accounts, checks delivery against the server, signs out both apps, then
stops the server and removes the test simulator. No existing account is needed.

The separate reminder test sets an alert through Chat info. The server fixture
moves its date forward from a second session. The test waits for a new
message from that session and opens Settings. A blank tap on the Home Screen
checks the app process before each real banner tap. The test checks that
the tap launched a new process after termination and reused the suspended
process on the second run. Back must return to the inbox in one step.
A third tap switches from an encrypted conversation while the keyboard
is visible. The draft must stay in its original conversation.

The recovery test builds an [older Matrix device](../apps/mux3/tests/RecoverySeed.swift)
using the same MatrixCore libraries as the simulator app. It creates a backup
on the disposable server, sends an encrypted message, waits for the upload
and signs out. A fresh Mux login must initially show a locked message.
The test tries a blank key, a wrong key and the saved key. It then checks
the original message and the system clipboard after a foreground termination
with the server offline. It goes Back, relaunches again and checks the inbox
before reconnecting. The test passes credentials and the temporary key
through pipes, with driver recording disabled.

The permissions test revokes microphone and contact access in a disposable
simulator and declines the system notification prompt. Each **Open Settings**
action must launch the system app. It then returns to the same Mux process,
checks the saved reminder and signs out.

The paste test copies a received photo, pastes it into a draft, cancels,
checks the draft and server, and sends it on the second try. Another
app supplies a PDF and a web link. The peer downloads both uploads,
checks their byte counts and file signatures, and receives the link as text.

## Verification on 2026-12-12

| Area | Result |
| --- | --- |
| Apple builds | The original Exact output and the packaged app both declare iOS 17.0 in the executable and plist on simulator and device. Both include the declared camera, microphone, contacts and speech purposes, a visible status bar and iPhone and iPad families. Only the simulator bundle is signed. |
| Clipboard | Copied a multiline received message containing quotes, accented text and Arabic. Reopened offline, copied a sent message, checked the draft and reconnected. The test reads the simulator clipboard after each action. |
| Photos | Sent a captioned photo through Synapse. Copied the caption as text and pasted the image into another app with the system Paste control. It decoded the 120 by 120 PNG. The model test covers metadata removal, size limits and unreadable data. |
| Composer paste | A received photo and a PDF from another app both opened the review screen. A web link went into the field. The recipient downloaded the captioned JPEG and the PDF. With a PDF on the clipboard, the edit menu hid Paste while editing an existing message. |
| Interruption and restoration | The clean simulator run switched away mid-drag, resumed the same process and moved the inbox on the first drag. It sent and received messages in a 52-message chat, stopped the server and the app, reopened the cached chat with its draft, then reconnected. A separate run also exercised a search sheet and reading older messages during an incoming event. |
| Encryption | Two independent app installs exchanged and decrypted messages in a private Megolm room. The server had ciphertext events and neither test string in its timeline. Both app sessions were removed on sign-out. |
| Key recovery | On a fresh install, the locked message had no copy or forward actions. Blank input kept Restore disabled. A wrong key showed a specific error. Submitting the saved key with Done unlocked the message. Copy returned the original text. The test used a disposable local backup. |
| Permission denials | On iPhone SE and 17 Pro simulators, voice messages, reminders and contact names opened Settings and returned to Mux. The SE sometimes showed the Settings home screen. The test checks the app launch only. Camera and on-device speech still require hardware checks. |
| Chat actions | Verified a swipe reply, edit, reaction from the searchable 1,906-entry catalog, text forwarding, a bookmark jump and a link opening in the in-app browser. Searched older indexed messages and a chat's photos. Read receipts default off. With them enabled the peer saw Read after the latest messages were visible. |
| Organization | Exercised labels, pin and mute, merging and unmerging chats, separate drafts and destinations, accepting an invitation, creating a space and adding a chat. Created an encrypted group, invited a test user, changed a local nickname and updated the shared group name and picture. |
| Reminders and scheduling | A local reply reminder uses a generic notification and a session-specific hashed identifier. Tapping opened the right chat from suspension and after termination. The device schedules the next 60 reminders. Delayed messages are separate. A test server with delayed events enabled accepted cancellation and delivered a scheduled message while Mux was stopped. The disabled server hid scheduling. |
| Media | Sent a still photo, file, animated GIF, video and synthetic voice clip. The GIF matched its input byte for byte. Opened the gallery, played video, zoomed profile pictures and exercised audio speed controls. The photo library picker accepts videos. GIF search from an external service is outside this build. |
| Local state and accessibility | Tested light and dark, a compact phone, the largest text setting and the keyboard. The optional Contacts setting handled denial, authorization and revocation on a disposable simulator. Model tests check that original names replace address-book names in saved rows and merged tabs. |
| Existing app | All 80 app tests and 41 repository script tests passed using the pinned Apple notification source and a dedicated simulator. Six more release checks passed with the existing build 16 archive. The App Store distribution check requires a signed export and does not apply to the recipient-signed preview. |

The encrypted offline snapshot holds at most 300 chats, 16 recent histories
of up to 60 messages, the associated drafts and one mapping from a random
route token to a room. When iOS restores the previous screen, Mux resolves
that token against the saved inbox before showing a conversation. Without
a saved scene, Mux resumes the chat marked open in that account. Back removes
the mapping. Older caches require an explicit iOS route. A missing room
returns to the inbox. Switching tabs in a merged chat updates
the saved destination. The snapshot uses AES-GCM with a
session-specific Keychain secret. The model suite checks wrong keys, tampering,
out-of-order saves, eviction and sign-out. Cached chats stay read-only for
sending until the session reconnects. The OS may reclaim cache files.

## What still needs a separate test

Use a dedicated signed device build before drawing conclusions about swiping
Home on the affected phone, microphone audio, camera capture or successful
on-device speech recognition. The simulator exercises picker paths and permission
failures. Production APNs, notification service extensions and the shipping app
group are not configured here. Local reply reminders work independently of push.
Live network bridges, remote contact matching, production account recovery,
desktop and distribution remain outside the verified scope. The sample network
badges use fixture data. No real bridge accounts were connected.

## Direct import of the shipping app

The full check on `79621c62`, `9a004608`, upstream `e8285f9b` and the
local branch at `accba8f9` produced the same six unavailable imports and
eight missing exports as the earlier experiment below. The two most recent
runs agreed on every diagnostic, source file and message.

The shipping app still uses the [pinned Apple host](../patches/exact/README.md).
On 2026-12-12 the Exact 3 checkout at
[`e253bbdc93`](https://github.com/expo/exact3/tree/e253bbdc934e54f3c03ddeb2a393d134f82a2783)
could migrate all 56 Contract files. Both full iOS checks failed. No compatibility
stubs were added to Mux.

### Repeat the import check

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
| Apple integration | The native view context alone lacks the shipping module's storage and asynchronous bridge. The experiment above supplies an app-owned session and links MatrixCore through Swift. |
| Desktop | The beta checkout does not include the production macOS app host. Keep the existing Mac build usable. |

### Earlier native comparison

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
