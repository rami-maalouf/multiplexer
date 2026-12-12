# Install Mux

Status reviewed on 2026-11-10. Mux is early software; keep another Matrix client
available while trying it. It needs your own Matrix account and homeserver.
To add WhatsApp, Instagram or LinkedIn, the homeserver also needs the relevant
bridge. [The self-hosting guide](self-hosting.md) describes that setup.

## iPhone

Mux targets iOS 17 or newer. Everyone uses the same [main iPhone preview](https://appdrop.app/d/nb2nfrv68c)
for shared releases. Install from that link using your own Apple account, and keep using
the same account for updates. When AppDrop shows that automatic updates are on, new
versions install while AppDrop VPN is on. You can also reopen the link and tap
**Update available**. Publishing makes the new version available to everyone on that link.

A copy installed directly from a Mac or from another drop may have a different app
identifier. On December 7 the main link installed a second icon beside the maintainer's
direct install. The direct install was updated separately from build 1 to 7. If you have
two copies, keep the one with your chats signed in until you have confirmed access to
your encrypted chats in the copy you plan to use.

When investigating a scroll freeze, get permission to read the numeric scroll log on
the selected device. Use the installed build number, which can differ from the drop
revision. For example, build 15 was revision 13.

```sh
bun scripts/ios-scroll-log.ts <device> <build> [bundle-id]
```

The command checks the installed version before copying only `Library/Caches/scroll-return.log`.
It does not launch the app. If two copies have the same build, specify the identifier of
the affected copy. A direct install and an AppDrop install can have separate containers.
An in-place update can retain older log entries. Check for a new `watching` line after
the update and match the test time before drawing conclusions.

TestFlight archives have been uploaded, including build 4 on 2026-11-08, but this
repository does not publish a verified public TestFlight invitation or App Store
listing. Upload receipts do not establish beta approval or availability.
If the preview link is unavailable, use [the source build guide](../CONTRIBUTING.md)
or another Matrix client. Native source reproduction still requires the Exact
integration patches described there.

In Mux, enter your base Matrix domain, user name and password. The domain must
serve the Matrix well-known client configuration, or enter the homeserver's
hostname directly. Your full Matrix ID keeps its original domain.

## Preview diagnostics

Mux sends Expo Observe launch and screen timings, feature usage, and diagnostic errors. On Apple devices a fatal signal is recorded on the next launch. Records include app and OS versions and an installation identifier. Screen records use route templates. Messages, search terms, contact details, room IDs and credentials are excluded from the authored events. Settings → Feedback lets you send a positive or negative rating.

## Mac

A native Mac app exists, targeting macOS 14+ on Apple silicon. Desktop navigation,
messaging, search and file drops have development/test-account evidence. A public
signed, notarized Mac download and clean-Mac installation have not been verified.
There is no configured automatic update channel. Build locally with
[CONTRIBUTING.md](../CONTRIBUTING.md); see [Mac distribution](mac-distribution.md)
for the remaining release gates. Do not disable Gatekeeper to work around an
unqualified download.

The separate [`mx` command-line client](../cli/README.md) also runs on Apple
silicon Macs. It does not require the Exact UI framework.

## Browser and Android

Mux does not ship a working Matrix web or Android client. Use a compatible Matrix
client, such as [Element Web](https://app.element.io) or
[Element X](https://element.io/app), with the same homeserver and account.

## Notifications

The iPhone app uses APNs and a Matrix push gateway. Sender/text notifications on
a locked iPhone were confirmed on the maintainer's development build. Production
gateway configuration serves both sandbox and production APNs. A fresh production
archive and App Store distribution export passed all signing, provisioning,
extension and sender-photo checks on 2026-11-12. This establishes packaging for
TestFlight and App Store builds; physical production delivery still needs a
message received on an installed distribution build.

For a development build installed from a Mac, use
`bun scripts/install-ios.ts --device <phone-udid>` from the repository root, with
`APP_PROFILE` and `EXTENSION_PROFILE` set to the matching development profiles.
The ordinary framework build does not package remote push. See
[the build guide](../CONTRIBUTING.md#run-the-app). After installing, open Mux once
and allow notifications. Registration retries after a transient failure while
Mux is visible and runs again when you return to the app. Sender photos use the
iOS communication-notification layout, with locally rendered initials when the
profile has no usable photo. Photo fetching has a short deadline and the message
still arrives if it fails. This does not request Contacts access. Development
profiles must include the Communication Notifications capability.

### TestFlight and App Store

Both use the same production APNs route and notification extension. Build through
`./scripts/testflight.sh <next-build-number> --export` to sign without uploading,
or omit `--export` to upload. Xcode's automatic distribution signing needs an
authorized Apple account. The exported app profile must grant production APNs,
Communication Notifications and the shared App Group; the extension needs its
matching identity and shared access. These checks were run against an actual
signed export, with no distribution artifact tests skipped.

### AppDrop previews

The shared release target is drop `nb2nfrv68c`, bundle `com.ramimaalouf.multiplexer`,
and Apple team `3V2UU7RRK9`. Use the same link for all testers and releases. From
the repository root on the Mac with the drop's management credential, run

```sh
bun scripts/publish-ios-preview.ts --check
bun scripts/publish-ios-preview.ts <next-build-number>
```

The publisher requires `main`, checks the app and extension identity and entitlements,
and sends an explicit update to this drop. It checks recipient-signing mode before upload
and reads back the published build and revision. For a local package only, use
`bun scripts/preview-ios.ts <build-number>`.

Keep **Who Can Install > Anyone with the link**. The Apple team above identifies the
source archive. AppDrop signs the installed copy for each recipient. For a device-level
check, record the build and installed identifier of a tester's existing AppDrop copy.
After updating, confirm the new build has that same identifier and the tester's existing
chats open. Signing with another Apple team can also affect push notifications.

**The gateway is chosen at build time.** The maintainer defaults in
`ios.config.json` use `sygnal.ramimaalouf.com`; self-hosted builds use their own
`ios.config.local.json` and the [iPhone setup command](iphone-self-hosting.md#configure-once).
Signing in to another homeserver does not change the build's configured gateway.
The app registers an `event_id_only` pusher: the gateway receives room/event IDs
and device routing data, and sends a generic alert through Apple. The notification
extension fetches the event from the homeserver and renders its content on-device.
The gateway is separate infrastructure from your homeserver; running your own
Synapse does not make the shipped push path fully self-hosted.

For your own build and gateway, follow [Build your own iPhone app](iphone-self-hosting.md).
The app and packagers consume one identity/gateway configuration and derive the
shared identifiers. Configure Sygnal and Apple's profiles to match. The server
inventory remains an operator example, not a drop-in public push service.

On Mac, notifications are local and need the app running. A real macOS system
banner remains unverified in the recorded development checks.
