# Mux on Exact 3 for iPhone

The [experiment](../apps/mux3/app.contract) runs on iPhone and iPad
simulators. Both kits use Mux `82cab32`. The original uses Exact 3
`feat/ios-package-calls` at `7368360f`, based on [Expo's 30cc576c](https://github.com/expo/exact3/tree/30cc576cac3d29c1c88112d5a0ce15bd366b4725).
The [second kit](#integrating-the-upstream-changes-through-pr-880)
includes upstream changes through `d746e3cc`. The experiment uses
separate app identifiers, a separate Keychain entry and its own Matrix stores.
Build 16 and the Mac app still use the [pinned Exact 2 host](../patches/exact/README.md).

Try the sample inbox to judge scrolling, message actions and the composer.
For delivery, encryption and offline recovery, use the [disposable test
server](#repeat-the-checks). The iPhone experiment reuses MatrixCore but
[replaces the interface](#why-the-iphone-experiment-feels-different).
The [original app](#direct-import-of-the-shipping-app) still has 14
compiler errors on Exact 3, and this build has no production push setup.

The [original test results](#verification-on-2026-12-12) cover the first
kit. The [migration report](#repeat-the-import-check) was added at
`d66f08b`. The [development builder fix](#two-small-fixes-for-review)
at `2f0f51fd` applies to the older inspector revision. The unmodified
registration tests passed on `4821638d`. Leave that patch out of new
integrations. The [returning control](#returning-to-a-control-after-back) and
[input](#building-an-editor-without-focus-listeners) fixes can each be
reviewed separately. To try the same app with the upstream changes
through [PR 880](#integrating-the-upstream-changes-through-pr-880), use
the separate kit under `research/mux3/after-880/`.

## Why the iPhone experiment feels different

The private Mux 3 install is build 1, based on `d746e3cc` with local
iOS patches. The seven simulator scenarios established that people can
exchange messages, recover history and reopen a draft. They never compared
the interface, finger tracking, frame times or recorded sound with build 16.
The iPhone and simulator builds had identical `hello.plan` files.

The [original interface](../apps/multiplexer/app.contract) defines 30 routes.
The [experiment](../apps/mux3/app.contract) defines three, with SwiftUI
handling other presentations inside those screens. This counts routes,
not features. The [welcome screen](../apps/mux3/modules/apple/AccountScreens.swift)
is an intentional redesign. It gives sign-in one clear action, shows the
networks and lets someone explore without connecting an account.

| Interaction | Shipping Mux | Mux 3 build 1 |
| --- | --- | --- |
| Chat and composer | [Floating title and buttons](../apps/multiplexer/chat.contract), a glass group and messages visible behind the field | [Header and composer](../apps/mux3/modules/apple/ThreadScreen.swift) occupy separate rows. [Plain buttons](../apps/mux3/modules/apple/SharedViews.swift) use thin material and the field uses a system fill. |
| Back and sheets | The router models sheets, chat info and media. UIKit knows which screen owns the transition. | UIKit still hosts the stack. The app hides its bars and adds a [pan gesture](../apps/mux3/modules/apple/MuxModule.swift) that moves content by 35% of the drag before requesting Back. The [inbox picker](../apps/mux3/modules/apple/InboxScreen.swift) is a real SwiftUI sheet with medium and large heights. |
| Voice | One tap starts [recording in the conversation](../apps/multiplexer/voice.contract). Input levels animate live and the draft replaces the field. | The mic opens a [second screen](../apps/mux3/modules/apple/VoiceNoteScreen.swift). A second tap starts recording. The waveform icon stays static while a timer runs. Playback and the measured waveform appear after Stop. |
| Message history | The transcript creates rows as needed and loads more at the start. | A vertical stack lays out the loaded rows and a button fetches earlier messages. This is a reason to measure scrolling on a long chat. No device timings were collected. |

### Native controls on stock Exact 3

On [790fcb33](https://github.com/expo/exact3/tree/790fcb333dc5500cbf176248924460c382b3c454),
a small app using an outlet and `choose "/choose" modal Choose detents="medium,large"`
built without local patches. Its executable links Apple's glass and navigation
classes. The generated sheet configuration includes both heights. On a fresh
iPhone 17 Pro simulator running iOS 27.2, tapping the glass button opened the
half-height sheet and Done returned to the original screen. The older
`navigationDetent` attribute passed the compiler and planner but failed in the
iOS core build, even after removing glass. See the [reproduction](exact-feedback/issues/20261213-ios-sheet-height-migration.md).

The same simulator opened the Mux 3 sample inbox, inbox picker, conversation
and recorder, then returned to the conversation on Cancel. No microphone
or real account was used. Local screenshots, both reduced source examples
and their checksums are under `research/mux3/ios-experience/`. The shipping
screenshots use different sample data, so compare the layout and the controls.

Keep the welcome screen. For the rest, start with the shipping chat, first
testing a single flow from inbox to conversation, inline voice draft and
back. Compare it on the same phone with the same messages before counting
the flow as restored. Retain app code for the SDK and device services the
new host cannot supply.

### What the upstream checks establish

On [a935922c](https://github.com/expo/exact3/tree/a935922cb8e06cbc4de98bebd75502ac59cd6e31)
the direct port of the 56 original Contract files still produced the same
six unavailable imports and eight missing exports. The experiment passed
`contract check`, but the unmodified iOS core build rejected
`command.writeText` and `modules.send`. The local package work lets the app
copy text and receive a reminder tap on launch. The framework already
supplies glass, navigation controllers and sheet presentations. No pull
request was opened for this experiment.

The build 2 source at `8e421bb` stamps the version and drops an invalid
`navigationBack` reference. The compiler warning disappeared and a copy
of the build 1 plist took the new version. The installed app remains build 1.

The local Exact branch `compat/ios-package-calls-4821638d` at `5ed5c852`
is an intermediate integration, separate from both kits. On that tree
344 Apple tool tests passed and 38 were ignored. The broader gate passed
81 checks, skipped 22, failed the Studio server connection test and timed
out on the blocking table checks. Both full prebuilds stopped when the
toolchain manager failed to download the Rust manifest. No device build
from that tree was installed. The clean compiler and native controls above
were checked separately with the installed Rust toolchain.

## Try it

With the local simulator kit, unzip `mux3-simulator.zip`, keep the folder together
and open **Launch Mux 3.command**. The kit includes the simulator bundle and
launcher. It requires Xcode with an iPhone 17 Pro simulator runtime and Bun.
Both versions of the experiment use the same simulator app identifier.
Launching the other kit replaces the installed experiment and can reuse
its data. The shipping app has a different identifier.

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

To try message search, open Maya Chen and tap the magnifying glass. Search
for `ride` and tap anywhere on the matching row. The same action in the
inbox searches across chats. With the largest text sizes, the match comes
first. Press **Search** on the keyboard to see the sender and date below it.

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

When the saved inbox opens offline, you can still go to **Settings**,
tap your account to copy the Matrix ID and change the accent color.
Choose **Retry** once the server is back. Privacy, key backup and sign-out
controls return when the session reconnects.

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
Tap your account in Settings to copy your Matrix ID. Chat info can also
copy another member's Matrix ID. These actions use the Contract command
`writeText` through the iOS clipboard package. The manifest grants write
access only. Both detail screens reserve an empty message for Back.
Every nonempty message, including `back`, is literal clipboard text.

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

### What belongs in Exact

The [beta package plan](https://github.com/expo/exact3/blob/acc1bf0b768cbf09126a820d96f7eb89b8085ff7/llp/1209.003-beta-packages-lifecycle-and-external-distribution.rfc.md)
names 13 packages. It includes clipboard text, local reminders, keyboard
events, the photo picker and selected media capture operations. Mux uses
the new clipboard command and asks for a local launch identifier once per
scene. The app owns its chat selection, drafts and permission prompts.
The system keyboard handles the editor. Mux has no second keyboard observer.

The same plan places remote push, the in-app browser package and external
native package distribution at 1.0. For this experiment, Safari opens
links in an iOS sheet and the Mux build links the local Matrix SDK.
Other apps still need their own setup to link an XCFramework.
Remote push needs a signed app, its notification
extension and the matching shared storage.

## Build from source

Tested with Apple silicon, Xcode 27.2, the iOS 27.2 simulator, Bun and Rust
1.100.1. The deployment target is iOS 17. Reserve several GB for the simulator,
build cache and tools. Use a separate checkout at the revision above and its
pinned toolchain. The build looks for `../exact3-ios` beside the Mux checkout.
An explicit `EXACT3` takes precedence.

If you have the local `research/mux3/exact3-ios.patch` instead of the framework
branch, start with a clean Exact 3 checkout at `30cc576c`. From the Mux directory,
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
| `exact3-ios.patch` | Local framework changes relative to `30cc576c`. The app build does not create or apply this file. |
| `after-880/` | A second simulator kit, unsigned iPhone archive and checksums for the integration at `d746e3cc`. |
| `exact3-ios-after-880.patch` | Full framework diff for [main at d746e3cc](https://github.com/expo/exact3/tree/d746e3cce99007fa5f2cd346135a61c142dbc5c1). Apply it once on a clean copy of this revision. |
| `exact3-ios-after-822-215708a5.patch` | Compatibility build of [PR 822 at 215708a5](https://github.com/expo/exact3/pull/822/commits/215708a524ab62a2235720237b032471ecc3322b), including header search. |
| `exact3-ios-after-822.patch` | Separate compatibility check for [PR 822 at be3ba0ba](https://github.com/expo/exact3/pull/822/commits/be3ba0bafb3aad73ddc3d6d4083464bac0189227). Use only on that revision. |
| `exact3-ios-after-794.patch` | Earlier compatibility check for [PR 794 at 0e232319](https://github.com/expo/exact3/pull/794/commits/0e2323191ef74be616ff3713ef0e7a3cba1d5c9f). It predates the keyboard and field focus changes. |
| `ios-development-seeds-d746e3cc.patch` | Single-file fix for the development builder at `d746e3cc`, including the inspector. It includes the five earlier substitutions. |
| `ios-inspector-return-d746e3cc.patch` | Restore input to a returning view when its title or layout changes. Includes the repeat-tap regression test. |
| `ios-input-only-d746e3cc.patch` | Compile the Notes sample and plain text inputs that listen for edits alone. |
| `ios-applier-loops-d746e3cc.patch` | Isolate five Swift lint fixes and update the matching removal test. |
| `review/` | Individual framework fixes and test changes for clean copies of `30cc576c`. |
| `simulator/`, `device/` | Per-platform static libraries and JSON plan and build reports. |

Apply only the full patch that matches the checkout. The top-level
archives use `exact3-ios.patch`. Those in `after-880/` use
`exact3-ios-after-880.patch`. Build each pair in its own Mux checkout
since the packaging script always writes to `research/mux3/`. Use the
patches under `review/` for separate checks on a clean checkout. Run
`shasum -a 256 -c SHA256SUMS` in each directory containing archives.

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
`7368360f` (`6572a8883274e1fa9595f86eaf4820e1751d625f`). It also
applied cleanly at `bc6875f9` and matched Git's merge of the two branches.
The clean patched tree passed 326 Apple tool tests, 34 session tests,
18 source checks, 11 stamp tests, two native-view tests and 18 piece checks.
The tool suite left 38 opt-in tests out of this count.

The Exact gate passed 100 units twice with extended build and run budgets.
The first run executed 20 and reused 80. Starting with an empty results
cache executed 99 and reused one duplicate Contract command. The two
runs reported seven and 23 timing overruns respectively. Both skipped
16 checks for unavailable prerequisites, including two Apple graphics
checks that require the pinned simulator runtime. A separate run of
`cargo test --locked -p contract --test behavior`, the reused command,
passed 77 tests with one ignored.

For the keyboard and standalone native-view simulator tests, a separate
copy used the installed iOS 27.2 runtime in place of 26.5. Both passed.
The repository's simulator pin is unchanged. The keyboard check includes the
first appearance, dismissal and duplicate reports. The standalone view
sent an event to Contract and checked its controls, deployment target
and camera explanation.

At the same iOS 16 deployment target, Hello matched upstream at 1,590,560
executable bytes and 1,594,188 bundle bytes. All 341 imported symbols
matched. The executable had no clipboard writer or local launch adapter.
Honoring Hello's declared iOS 17 minimum added 1,328 bytes.

The base includes [keyboard geometry](https://github.com/expo/exact3/pull/816),
[autofocus](https://github.com/expo/exact3/pull/823) and
[focus and blur events](https://github.com/expo/exact3/pull/824).
The local patch leaves the field and keyboard handlers intact.
The local branch uses the 500-line increments specified in
`apple/ratchets.toml` for two source limits. No files were excluded.

| Counted source | Old limit | Upstream | With patch | Local limit |
| --- | ---: | ---: | ---: | ---: |
| View applier | 9,500 | 9,777 | 9,783 | 10,000 |
| All files in `apple/swift` | 15,000 | 15,156 | 15,168 | 15,500 |

### Compatibility with spoken names and header search

[PR 822 at be3ba0ba](https://github.com/expo/exact3/pull/822/commits/be3ba0bafb3aad73ddc3d6d4083464bac0189227)
includes the spoken names from PR 794. Its merge conflicts with
five files in the patch. The separate integration resolves them and
passes the compiled plist through the Swift linker once. Development
and release simulator builds of a small native view kept the alternative
name, pronunciation hint, iOS 17 target, iPhone family, visible status bar
and camera explanation. The tests covered 327 Apple tool cases, 34
session checks, 18 source checks, 11 stamp cases, two native-view tests,
the spoken-name schema and 18 piece checks. This compatibility patch
reproduces tree `b947a3b0c7e2f97a8e1f65c953f816370336e395`.

The main patch applied to `afa229ba` and that earlier PR 822 variant
applied to `215708a5`. All 240 test substitutions matched on both.
However, [header search](https://github.com/expo/exact3/pull/848)
put both revisions above the earlier source limits. The first build at
`215708a5` also exposed [three false positives](exact-feedback/issues/20261213-ios-header-search-trips-unrelated-host.md).

The separate patch for `215708a5` reproduces Git tree
`15c7d8fdf9497dec0d71fb896dc37ccbe0aff75f`. It counts 10,052 applier
lines against a 10,500 limit and 15,437 Swift lines against 15,500.
Before adding the app hooks, the upstream counts were 10,046 and 15,425.
The key for a search field's associated object is a function. The button
test now checks the ordinary update path, and the recycling test inspects
the generated row hooks. Both still failed with intentionally broken code.

This revision passed 328 Apple tool tests, 34 session tests, 18 source
checks, 11 stamp tests, two native-view tests and 18 piece checks.
The simulator and unsigned device builds kept the same app plan bytes,
grants, deployment target and permission explanations as the pinned kits.
Rebuilding with the source check fixes preserved the generated Swift
and Rust bindings, plist, app plan and imported symbols on each platform.

All seven Mux simulator checks passed with the app from `82cab32` on
both `7368360f` and this separate integration. The integration run needed
one repeat. After the first two banners opened the right chat, the test
timed out waiting for the new inbox message before the third banner.
The unchanged reminder check passed on the next run. A diagnostic run
also repeated the cross-chat tap three times and found the draft in
the original chat each time. The cause of the sync timeout is unresolved.

Mux uses its own search sheet. A separate release build with a native
search field exercised the framework's navigation header. On iOS 27.2,
typing changed the bound Contract text. A Contract button cleared the
field, and canceling a second search reset the text and keyboard.
The driver did not expose the bottom search control in its snapshot,
so this check used the visible field and verified the rendered screen.

### Checking for overlapping work

At the later snapshots `864c60c7` on main and `465b6ecf` on PR 822, the
three small review patches still applied individually. Applying the
development fix and checking the 248 substitutions in 29 files, together
and for each of the 240 retired cases, found no missing or repeated
anchors. The review patches also applied separately to PR 820 at
`fbedaa59`. The Mux search fix lives in its own SwiftUI sheet, away
from the framework's [detail search work](https://github.com/expo/exact3/pull/853).

The full patches for `30cc576c` and `215708a5` also applied to those
newer main and PR 822 snapshots respectively. Both new trees already
contained 10,320 applier lines and 15,699 Swift lines. With the Mux
changes those counts reach 10,326 and 15,711, exceeding at least one
source limit in either patch. The release checks and app test results
in this guide apply only to the named build revisions above.

At [main after PR 880](https://github.com/expo/exact3/commit/d746e3cce99007fa5f2cd346135a61c142dbc5c1)
and [PR 822 at 5390fe3c](https://github.com/expo/exact3/pull/822/commits/5390fe3c45a79bb799f7af5e2bec3f179950cfa5),
the earlier full patches conflict in `pieces.toml`, including with
three-way application. The integration below resolves the main branch
conflict. The newer PR 822 snapshot has additional changes to the
property list and prebuilt libraries. Use the named revisions for the
downloads. The older PR 820 snapshot accepts the development diff as
text but lacks `FieldEvents.swift`, which the test runner needs.

### Integrating the upstream changes through PR 880

The local branch `compat/ios-package-calls-d746e3cc` starts at
`d746e3cc`. Commit `eaeaea61` isolates the session loop changes, and
`a6356982` adds the package integration. Applying
`exact3-ios-after-880.patch` to the base reproduced the final tree
`27686517762e39e53417c91786a4f7e8277d2983`.

On `d746e3cc`, the conflict was in the source accounting for the
session door. Both changes added an entry after the HTML reader.
The separate integration keeps the upstream height retry and all
119 existing piece definitions. Removing the eight additions for
the iOS integration reproduces the upstream table.

The unmodified checkout failed six of 18 Apple source checks. The
existing fixes covered the development test table, IPv6 handling
and formatting in `Select.swift`. The two header search corrections
from the earlier [search check](exact-feedback/issues/20261213-ios-header-search-trips-unrelated-host.md)
also apply here. One uses a function for the key that identifies the
editor owner. The other checks normal button updates after the early
return for the native search field. The recycling test checks only
the generated row hooks. Intentionally reversing the two button calls
and adding a field to those hooks each failed the intended assertion.

The sixth failure was the existing source overrun. The counts below
include the inspector, search editor and search results. The package
hooks and formatting add six lines to the applier and twelve overall.
Replacing the nine uses of `forEach` flagged by Swift lint in the
session files adds one line to scene disconnection. There are no new
exclusions or changes to byte limits.

| Source at `d746e3cc` | Upstream count | Upstream limit | Integrated count | Local limit |
| --- | ---: | ---: | ---: | ---: |
| View applier | 10,670 | 9,500 | 10,676 | 11,000 |
| All Swift host files in `apple/swift` | 16,062 | 15,000 | 16,075 | 16,500 |

All 329 active Apple tool tests passed, with 38 opt-in cases omitted.
All 34 session tests, 18 source tests, 11 stamp tests, two regular
native-view checks, five piece table tests and 18 source accounting
checks passed. The 11 changed Swift files passed strict lint and
formatting checks. Rustfmt accepted all 27 changed Rust files.

On tree `f858d1f8ad9209464ccd6b4b82e9c2ed87031d9f` the framework gate
passed 100 selected checks with build and run budgets of one hour each.
It ran 99 and reused one result. It reported 30 timing overruns and
skipped 16 checks for missing prerequisites. These include the two
graphics checks for iOS 26.5. The separate graphics results below
are from the archive branch and an iOS 27.2 simulator.

The two optional native-view tests found a mismatch in the test
helper. The new map fixture reported `visible` after checking its
controls and changing badge. The helper also expected the panel's
iOS minimum and camera explanation. Each fixture now supplies its
own expected report. Both normal tests and both simulator tests
passed on the final tree. The simulator used iOS 27.2, then the
runner restored the 26.5 pin. Only `apple/tool/tests/native_views.rs`
changed after the builds. The final gate passed all 100 selected
checks, running seven and reusing 93. It skipped the same 16 checks
and reported four timing overruns.

Both Mux archives in `after-880/` were built from `82cab32` with
the earlier tree `f858d1f8`. Each platform rebuilt all 50 archives.
Compared with the original downloads, both apps kept the same deployment
target, usage descriptions, icon and grants. In the 4,875-byte plan only bytes 16
through 23 changed. This is the kernel schema digest. The upstream
schema added `searchResultsPlacement`. The simulator app passed strict
signature verification. The iPhone app is unsigned.

The extracted apps matched both built bundles byte for byte. Launching
the extracted simulator kit on a fresh device set created one iPhone 17
Pro. Opening it again reused the phone and returned from a sample draft
to the signed-out screen. On iPhone and iPad mini the installed program,
plan and plist matched the builds. Tapping the middle of a short result
highlighted the selected message. A draft survived one Back action and
reopening the chat. At the largest iPhone text setting the matching
text stayed above the keyboard. The images in `after-880/samples/`
show only local sample data.

The iPhone archive in that folder remains unsigned. On December 13
a private copy was signed with a development profile for a paired
iPhone. The executable UUID, plist and bundled resources matched the
device build. The installed-app list confirmed **Mux 3** version 1.0,
build 1 at `com.ramimaalouf.multiplexer.exact3`. Its only Keychain
group is its own app identifier. The install left the shipping app
and the public preview unchanged. The phone was not used for a login
or a messaging test.

The iPhone 17 Pro simulator passed all seven checks with the new
build. Messaging, search, notifications, account settings and paste
passed on the first run. Recovery timed out waiting for the chat title
on the first visit to the encrypted room. The permission check timed
out waiting for the notification prompt. Each passed on an unchanged
rerun and again with the driver recording button positions. The first
runs did not capture which control received the tap.

A separate reproduction put the text “Did you see Earlier plans?”
in the preview of the newer **Ferry plans** row. The driver checked
that **Earlier plans** was present, then tapped the first button
containing those words. The phone opened **Ferry plans**. The
[recovery test](../scripts/exact3/smoke.ts) keeps that preview above
the target and selects the conversation by its title, both online
and offline. The driver now uses the same accessibility snapshot to
check the connection state and choose the button. It waits for two
consecutive matching positions before tapping a chat, a reminder
control or the notification permission choice. No timeout was extended.

### Two small fixes for review

These notes describe the pinned revisions. On `4821638d` the unmodified
development builder passed both registration tests across all 240 cases.
The old development patch is unnecessary there.

The first two fixes in `research/mux3/review/` are independent diffs.
Both are included in the main patch and the PR 822 variant. Use each
smaller diff on an unpatched checkout at `30cc576c`. They also apply
individually at `bc6875f9` and on [PR 822](https://github.com/expo/exact3/pull/822)
at `be3ba0ba`. The [navigation PR](https://github.com/expo/exact3/pull/820)
changes different cases in the same test table and proposes the same two
source limits. Recheck the counts and test table if it lands.

For the pinned revision, use `ios-development-seeds.patch`. The development builder could
no longer find [five test substitutions](exact-feedback/issues/20261212-outdated-test-patches-block-the-ios.md)
after image clipping, navigation, autofocus and field focus changes.
On a clean copy of `30cc576c`, the registration test failed on
`accepts-wrong-base`. Updating only `apple/tests/seed_patches.json`
passed both registration tests and the parity check for all 240 retired cases.
The local branch `fix/ios-development-seeds` at `6aafbb36` passed all
10 selected gate checks, with five others skipped.

For a checkout with the native inspector, use the complete six-change
version, `ios-development-seeds-d746e3cc.patch`, on its own. The inspector
calls `modalEntryController` from a different file. Matching only the
signature lets the Swift declaration retain its original access level.
The five-change patch failed the registration test on `d746e3cc` at
that declaration. The six-change version passed both registration tests
and the source parity check. The local branch
`fix/ios-development-seeds-inspector` at `2f0f51fd` passed all 10 selected
checks. Five checks were skipped and two exceeded their timing estimates.
The production Swift files stayed unchanged. Use this version by itself
when proposing a fix for a checkout that includes the inspector.

I checked the 248 substitutions on `30cc576c`, `215708a5`, `864c60c7`,
`465b6ecf`, `d746e3cc` and `5390fe3c`, together and individually for
each of the 240 cases. Swift parsed all six resulting navigation files.
On the pinned checkout the generated navigation code was byte-identical
to the five-change version.

With just the six-change fix on `d746e3cc`, a development build of a
three-route app linked the native inspector. I checked the signature,
the installed executable and the plist. On iPhone 17 Pro the app opened
Details in a sheet and returned through Conversation to Inbox. On iPad
Pro 13-inch it showed an inspector alongside the selected conversation.
The repeat tap on iPad exposed the independent input issue below.

`apple-ipv6-loopback.patch` changes only the Apple image loader. The
transport check rejected `http://[::1]/a` when Foundation kept the brackets
in the parsed host. On the same clean base, the check passed with only
this patch, including the invalid hosts, ports and user information cases.
The local branch `fix/apple-ipv6-loopback` at `2a2f8778` passed all
10 selected gate checks, with two others skipped.

To repeat each check, run its command from the clean checkout, apply the
corresponding patch with `git apply`, and repeat the same command.

```sh
cargo test --locked -p exact-apple-tool --lib seed_patches
cargo test --locked -p exact-apple-session --test source_contract retired_swift_seeds_have_full_out_of_band_parity
cargo test --locked -p exact-apple-session --test source_contract apple_off_main_lookup_scroll_priority_backoff_and_transport_invariants_hold_1240_005
```

### Separate graphics test fix

The [iOS icon comparison](exact-feedback/issues/20261212-ios-vector-fixture-syntax.md)
failed on a clean copy of `30cc576c` before running the first comparison.
The fixture generator used the old Contract grammar. The local branch
`fix/ios-vector-test-syntax` at `51ef5246` changes just six lines of
`apple/tool/tests/vectors/arguments.rs`. The same change is available as
`research/mux3/review/ios-vector-test-syntax.patch`. It is separate from
the framework patches and both app builds.

All six regular tests in `cargo test --locked -p exact-apple-tool --test vectors`
passed on that branch. The seven selected gate checks also passed.
Three checks lacked prerequisites, including the two iOS graphics suites.

I also applied the fixture correction to a separate copy of the framework
used by Mux. On the installed iOS 27.2 simulator, the eight icons matched
the Chrome reference at both 2x and 3x, in light and dark appearances and
in development and release builds. Across the 64 comparisons, at most
0.174% of a cell's pixels exceeded the channel tolerance. The limit is 1%.
The largest mean error was 1.18 against a limit of 4.

The separate product screenshot check compared all 12 drawn cells in
each of the four scale and appearance combinations. All 48 passed.
The native 8-row and 64-row cases passed 320 control comparisons and
detected each of the eight intentional defects at both list lengths.

On this copy the first run passed six of the eight optional tests.
After the icon opened the expected view, the simulator pasteboard command
timed out while closing the app. That test passed on an unchanged rerun.
The remaining failure was the device archive check below. Neither test
uses the Mux inbox or a Matrix account.

### Independent device and scene checks

The [device link check](exact-feedback/issues/20261213-ios-vector-archive.md)
failed on both the unmodified upstream checkout and the framework used
by Mux. An app with only vector drawings still pulled in the image symbol
resolver. A separate app with a symbol image and a vector correctly kept
the resolver. The device check measures a small test app against a control
with the drawing commands removed. It does not measure either Mux archive.

The independent branch `fix/ios-vector-archive` at `6a6606f9` keeps image
lookup in the mixed build. It moves typed rows between the two scene
catalogues, remapping roles and node kinds by name. Static icons no longer
link the interactive chart code. Resident sessions, streamed content and
apps with native views keep it. Both device checks passed on Xcode 27.2.

| Device check | Before | With the patch | Existing limit |
| --- | ---: | ---: | ---: |
| Extra executable bytes | 222,696 | 120,592 | 154,688 |
| Extra bundle bytes | 224,802 | 122,698 | 156,792 |
| Swift code in the vector archive | 33,000 | 18,580 | 18,668 |

The Swift measurement leaves just 88 bytes of headroom. Rerun on the
target toolchain before submitting this change. A separate simulator
probe checked chart accessibility, target selection, layer updates and
gesture reuse and removal. It decoded five records at four alignments
and rejected 2,498 malformed inputs.

On the archive branch alone the development fixture stopped at
`presents-dialog-before-apply`. I repeated it with the independent
five test substitutions, the fixture syntax correction and the installed
iOS 27.2 runtime. Both runtime checks, six regular tests and all eight
optional tests passed. This included opening and closing the app with
the CLI, pressing its icon button and confirming the named images.
The original branch and runtime pin were restored.

All 64 icon measurements matched the earlier run. The 8-row and
64-row screens passed 320 control comparisons and rejected each
of the eight deliberately introduced faults at each size. The 48
additional comparisons against Chrome passed twice in succession
in both appearances at both scales. The highest differing fraction
was 0.00550 and the largest mean error was 1.328. The limits were
0.01 and 4.

One light-mode screen included the iPhone's rounded edges and Home
indicator during launch. I installed that same binary in a fresh
iPhone 17 Pro simulator, compared the installed executable, plist and
plan, and captured it again after launch. All 1,206 by 2,622 pixels then
matched the corresponding baseline screen.

The final gate accepted 100 checks, including 89 reusable results from the
first run. It skipped 16 checks and recorded two timing overruns. On the
external build drive the first run had failed seven account lifecycle
cases. Even the clean upstream binary failed one case in three runs there.
With temporary files on the Mac's internal drive, the clean binary passed
three runs and the candidate passed five. The final gate ran the account
tests again. This does not identify the cause of the intermittent failure.

The [scroll test](exact-feedback/issues/20261213-ios-live-scroll-test.md)
and [native snapshot fixture](exact-feedback/issues/20261213-ios-native-side-table-fixture.md)
are independent of the link failure. The scroll test now checks the distinction
in LLP 1250.001. Core can accept an in-flight offset for the same live list.
It drops a future revision and an event for a different generation. The host
still rejects an offset aimed at replaced rows. Changing each of the three
worker rules in isolation made the corrected test fail. The local
`test/ios-scroll-offset` branch at `2fa5652d` passed the 13 active
image library tests. Its eight selected checks passed, with two skipped.

The snapshot test builds a row for every selected table before trying
invalid updates. The native fixture omitted six rows, so four tests
stopped at setup. The patch at `daca51fa` on `test/native-scene-sides`
supplies those rows and keeps the completeness check. All 31 active
native image-scene tests passed, as did 40 core and 27 image-scene
tests under the default configuration. The gate passed 11 selected
checks and skipped six.

With native features enabled on `30cc576c`, one separate core test
expected AppKit to present a WebView. The scene table at that revision
listed no host for WebView. On `d746e3cc`, which already includes
the AppKit entry, I applied only these two test changes. All 44 active
core checks, 31 image-scene checks and 13 image library checks passed.
The Mac implementation and the shipping app are unchanged.

### Returning to a control after Back

On the [inspector revision](https://github.com/expo/exact3/pull/858)
included in `d746e3cc`, [this small app](exact-feedback/issues/20261213-ios-inspector-return.md)
could open its iPad inspector only once. After closing it, the accessibility
snapshot still described the button as enabled and hittable. Tapping its
center hit the container. I observed the same failure in development and
release builds. The iPhone sheet could reopen.

The cause was in the shared update code. It checked a view's accessibility
state to decide whether to enable interaction. Updating a title or
resizing a column could refresh that state first. The fix records which
views need their input updated before refreshing the content. It leaves
the inspector implementation, presentation policy and Back behavior alone.

The release app then opened and closed Details twice on each simulator.
On iPad, Done restored the entire width of the conversation. On iPhone,
one Back action after the second dismissal returned to Inbox. The compiled
plan matched the original. I checked the installed executable and the
screenshots of the reopened panel and the returned conversation.

The existing iPhone callback test finished at Back. Changing the button
title on return and pressing it again produced
`walk control covered: Show again` on the original host. The extended
test now checks that the second press reaches the detail route.
Both development and release passed on `fix/ios-inspector-return` at
`1fd43d81`. The run used the six development test substitutions and
the installed 27.2 simulator runtime. Separately, all ten selected
checks passed on the branch, with five skipped and two over their
timing estimates.

### Building an editor without focus listeners

The [Notes failure](exact-feedback/issues/20261213-ios-input-only-field.md)
reproduces in a release build on `d746e3cc`. The compiler includes code
for focus and blur even when the app only listens for text edits. The
plain app needs no native event type, so Swift cannot resolve the name
`SceneNativeEvent`. Adding just a placeholder can hide this failure.

On `fix/ios-input-only` at `f2d0bbf4`, `Field.swift` uses the existing
field policy to select focus and blur calls. Canvas keeps its original behavior. Notes,
the unstyled field, a field with a placeholder, two editors with single
and multiline fields and the Hello control all built for the simulator.
The listener selection test passed. I compared the four plans that built
before the fix. All four stayed identical.

Tapping Title, Note and Title again in the listener app on iOS 27.2
produced three focus events and two blurs. The bindings retained both
values when switching appearance. Both fields also worked with only
the edit handlers. The unstyled field updated its bound title immediately
after typing. All ten selected checks passed, five were skipped and four
exceeded their timing estimates.

### Checking the independent changes together

The strict Swift linter flagged five uses of `forEach` in
`ApplierApply.swift` on the unmodified checkout. The separate
`style/ios-applier-loops` branch at `51bc07e6` uses loops and updates
the test substitution that simulates missing a removal. All ten selected
checks passed, five were skipped and six ran over their timing estimates.
The Hello release plan and the executable size stayed the same. The binary
itself changed.

On `d746e3cc` the four individual patches with that suffix reproduced
tree `9e2d2818734437a8ee52db13c74a071c30a10bd8`. Both registration
tests, source parity across all 240 cases and the repeat-tap test in
development and release passed together. The simulator run changed only
the runtime pin to use iOS 27.2, then restored it.

The nine separate review changes also applied individually and together
to `30cc576c`, `215708a5`, `d746e3cc` and `5390fe3c`. Use the
six-substitution development patch on the latter two and the earlier
five-substitution patch on the first two. The two original Mux builds
already include that fix and the IPv6 change. The remaining seven diffs
applied to both builds. This is a source compatibility check. The
downloads include the development and IPv6 fixes only from this set.

## Repeat the checks

```sh
./scripts/test-mux3.sh
bun scripts/exact3/smoke.ts
bun scripts/exact3/smoke.ts --reminders
bun scripts/exact3/smoke.ts --recovery
bun scripts/exact3/smoke.ts --permissions
bun scripts/exact3/smoke.ts --account
bun scripts/exact3/smoke.ts --paste
bun scripts/exact3/smoke.ts --search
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
and signs out. A different chat mentions the encrypted room in its
preview. A fresh Mux login must open the right room and initially show a locked message.
The test tries a blank key, a wrong key and the saved key. It then checks
the original message and the system clipboard after a foreground termination
with the server offline. It goes Back, relaunches again and checks the inbox
before reconnecting. The test passes credentials and the temporary key
through pipes, with driver recording disabled.

The permissions test revokes microphone and contact access in a disposable
simulator and declines the system notification prompt. Each **Open Settings**
action must launch the system app. The test returns to the same Mux process
and checks the saved reminder. At the sign-out alert, Cancel must keep the
server session. Confirming Sign out must remove it. The driver checks the
buttons inside the alert because the row behind it has the same label.

The account test starts in Settings and restarts there while the server
is stopped. It checks the copied Matrix ID against the server's response
before shutdown, while offline and after reconnecting. It opens Settings
again through the offline inbox and checks that the signed-in controls
return only after Retry. The session count must be stable until sign-out.
The sample inbox must never show the previous account.

The paste test copies a received photo, pastes it into a draft, cancels,
checks the draft and server, and sends it on the second try. Another
app supplies a PDF and a web link. The peer downloads both uploads,
checks their byte counts and file signatures, and receives the link as text.

The search test leaves an unsent draft in a 52-message chat. It filters
the results to photos, returns to All, increases the text size and checks
that the keyboard leaves the preview visible. It taps the middle of
the result, then checks the actual message with Copy. After an offline
restart, it repeats the search from the inbox for another message. Retry
must keep the draft, and the homeserver must never receive it.

## Verification on 2026-12-12

| Area | Result |
| --- | --- |
| Apple builds | The original Exact output and the packaged app both declare iOS 17.0 in the executable and plist on simulator and device. Both include the declared camera, microphone, contacts and speech purposes, a visible status bar and iPhone and iPad families. Only the simulator bundle is signed. |
| Extracted simulator kit | The installed executable, plan and plist matched the kit on iPhone 17 Pro and iPad mini. On iPhone, tapping the middle of a result highlighted the outgoing message. Searching again found the first incoming message and kept the unsent draft. On iPad, an inbox search for `picnic` opened the right message. A new draft survived Back and reopening the chat. |
| Earlier kit checks | The iPhone sample reviewed a pasted PDF, sent a sample reply and confirmed leaving the preview in dark mode at maximum text size. On iPad mini the reply stayed in the conversation after Back and reopening in dark mode. |
| Clipboard | Copied a multiline received message containing quotes, accented text and Arabic. Reopened offline, copied a sent message, checked the draft and reconnected. The test reads the simulator clipboard after each action. |
| Photos | Sent a captioned photo through Synapse. Copied the caption as text and pasted the image into another app with the system Paste control. It decoded the 120 by 120 PNG. The model test covers metadata removal, size limits and unreadable data. |
| Composer paste | A received photo and a PDF from another app both opened the review screen. A web link went into the field. The recipient downloaded the captioned JPEG and the PDF. With a PDF on the clipboard, the edit menu hid Paste while editing an existing message. |
| Search | On a short result, the space between the text and date used to ignore a tap. The same tap opened message 35 from the chat and message 29 from the offline inbox. Copy returned each selected message. On iPhone SE at the largest text size, the two-line sample preview fit above the keyboard. The clear button and filters have 44-point minimum targets. |
| Interruption and restoration | The clean simulator run switched away mid-drag, resumed the same process and moved the inbox on the first drag. It sent and received messages in a 52-message chat, stopped the server and the app, reopened the cached chat with its draft, then reconnected. A separate run also exercised a search sheet and reading older messages during an incoming event. |
| Encryption | Two independent app installs exchanged and decrypted messages in a private Megolm room. The server had ciphertext events and neither test string in its timeline. Both app sessions were removed on sign-out. |
| Key recovery | On a fresh install, the locked message had no copy or forward actions. Blank input kept Restore disabled. A wrong key showed a specific error. Submitting the saved key with Done unlocked the message. Copy returned the original text. The test used a disposable local backup. |
| Permission denials | On iPhone SE and 17 Pro simulators, voice messages, reminders and contact names opened Settings and returned to Mux. The SE sometimes showed the Settings home screen. The test checks the app launch only. Camera and on-device speech still require hardware checks. |
| Settings | On iPhone SE at standard and largest text, the exit alert showed the full question and both actions. Cancel kept Settings open. Leave returned to sign-in. All six 34-point color circles had 44-point touch targets. On iPhone 17 Pro, Cancel preserved the server session and Sign out revoked it. |
| Chat actions | Verified a swipe reply, edit, reaction from the searchable 1,906-entry catalog, text forwarding, a bookmark jump and a link opening in the in-app browser. Searched older indexed messages and a chat's photos. Read receipts default off. With them enabled the peer saw Read after the latest messages were visible. |
| Organization | Exercised labels, pin and mute, merging and unmerging chats, separate drafts and destinations, accepting an invitation, creating a space and adding a chat. Created an encrypted group, invited a test user, changed a local nickname and updated the shared group name and picture. |
| Reminders and scheduling | A local reply reminder uses a generic notification and a session-specific hashed identifier. Tapping opened the right chat from suspension and after termination. The device schedules the next 60 reminders. Delayed messages are separate. A test server with delayed events enabled accepted cancellation and delivered a scheduled message while Mux was stopped. The disabled server hid scheduling. |
| Media | Sent a still photo, file, animated GIF, video and synthetic voice clip. The GIF matched its input byte for byte. Opened the gallery, played video, zoomed profile pictures and exercised audio speed controls. The photo library picker accepts videos. GIF search from an external service is outside this build. |
| Local state and accessibility | Tested light and dark, a compact phone, the largest text setting and the keyboard. The optional Contacts setting handled denial, authorization and revocation on a disposable simulator. Model tests check that original names replace address-book names in saved rows and merged tabs. |
| Existing app | All 80 app tests passed. With the pinned Apple notification source, a dedicated simulator and the build 16 archive, 49 of 50 script tests passed. The skipped check requires a signed App Store export. The existing preview uses recipient signing. |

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

Use the signed test install before drawing conclusions about swiping
Home on the affected phone, microphone audio, camera capture or successful
on-device speech recognition. The simulator exercises picker paths and permission
failures. Production APNs, notification service extensions and the shipping app
group are not configured here. Local reply reminders work independently of push.
Live network bridges, remote contact matching, production account recovery,
desktop and distribution remain outside the verified scope. The sample network
badges use fixture data. No real bridge accounts were connected.

## Direct import of the shipping app

The full check on upstream `e8285f9b`, the local builds at `accba8f9`,
`17de78e3` and `7368360f`, the integrations at `215708a5`, `d746e3cc`
and `4821638d`, and clean `790fcb33` and `a935922c` agreed on every
diagnostic, source file and message.
The latest comparison removed the temporary directory name and
matched all 14 compiler diagnostics and the planner finding. The
six missing imports match the earlier runs on `79621c62` and `9a004608`.
The other eight errors concern `ClipboardItem` and seven notification
exports from the older API.

| Original source | Missing definitions | What works in the experiment |
| --- | --- | --- |
| [app.contract](../apps/multiplexer/app.contract) | `ClipboardItem` | Contract copies text. Swift copies PNG data and reviews attachments supplied by iOS Paste. |
| [app.contract](../apps/multiplexer/app.contract) | `notificationclick`, `requestNotificationPermission`, `notificationStatus`, `NotificationStatus` | Swift checks authorization. Exact hands the opening tap to the scene. |
| [remind-members](../apps/multiplexer/remind-members.contract) | `showNotification`, `closeNotification`, `NotificationEvent` | The app schedules, reconciles and cancels local reminders for the active account. |
| [voice-members](../apps/multiplexer/voice-members.contract) and [camera-members](../apps/multiplexer/camera-members.contract) | `@exact/media-capture` twice, `@exact/recording`, `@exact/camera` | The picker and audio file paths work. Live capture still needs a device check. |
| [transcribe-members](../apps/multiplexer/transcribe-members.contract) | `@exact/speech-recognition` | The native transcription path needs a device check. |
| [details-members](../apps/multiplexer/details-members.contract) | `@exact/in-app-browser` | A Safari sheet opens web links. |

At this revision the Contract operation `scheduleLocal` takes an ID and a
title. Mux also needs a due time, cancellation and a way to check permission.
The [local schedule](../apps/mux3/modules/apple/ReminderAlerts.swift) keeps those
behaviors together until the package exposes them.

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

The [stage command](../scripts/stage-exact3.ts) copies versioned app sources
from the working tree, converts the theme header, declares clipboard and
notifications, runs the official syntax migration and leaves two reports
in the port directory. It excludes the private environment, SDK binaries,
old host projects and signing assets.

The terminal lists unavailable imports, missing exports and other compiler
diagnostics with file, line and column. A package used by two files appears
twice. The planner still runs after a compiler finding. Either failure
sets a nonzero exit status. If a compiler changes the diagnostic format,
use the saved JSON. Run `bun test scripts/stage-exact3.test.ts` to check
which inputs are staged and how the summary handles unfamiliar diagnostics.

| Check | Result at the tested revision |
|---|---|
| `contract-ios.json` | Media capture occurs in two imports. Camera, speech recognition, recording and the browser account for one each. The other eight errors concern clipboard and notification exports. |
| `exact-ios.json` | The iOS planner refuses the first missing import before emitting a bundle. |
| Apple integration | The native view context alone lacks the shipping module's storage and asynchronous bridge. The experiment above supplies an app-owned session and links MatrixCore through Swift. |
| Desktop | The beta checkout does not include the production macOS app host. Keep the existing Mac build usable. |

For a direct port, migrate one feature at a time and run both checks again.
Start with literal text copy and local reminders. Check each operation in
the running app, including an offline copy and a tap after termination.
For camera and recording, map the actual media results and permission
states to the new API. Keep the native implementations until those checks
pass. A module that only satisfies the compiler would hide a missing feature.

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
