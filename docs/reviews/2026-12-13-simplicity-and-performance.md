# Mux simplicity and performance audit

13 December 2026 · source `1fbc7b2` · Exact 2 host `79621e7ce`

Mux can wait half a second to show messages it already holds. It can also request the entire chat again when a single link preview finishes. Both cases have a cheaper first step. Check whether the messages are already present, and let a row display the preview it already requested.

I would fix the first three correctness risks before broad performance work, then start with the reproducible delay in older messages. The app uses Exact Contract resources and Swift listeners. The equivalent of auditing React effects here is checking which resource keys change, which topics they watch, and what stays alive after a view disappears.

| Priority | Change | Evidence |
|---|---|---|
| High | Enforce the automated account and room rules in one place | Different write paths apply different rules |
| High | Make sync readiness unambiguous | A simulated timeout followed by success left observers missing |
| High | End the old room's editing and draft state on every switch | Two navigation paths bypass normal cleanup |
| High | Keep provider reporting out of Send and preserve failed selections | A held report stopped the next attachment |
| High | Reveal buffered history immediately | 510 ms with all required messages in memory |
| High | Separate link cards and hidden previews from transcript refreshes | Recorded native calls and traced subscriptions |
| Medium | Reduce inbox, profile, search and timeline work | Repeated reads in source, isolated contact matching timings |
| Medium | Make the website readable without startup scripts and respect reduced motion | CSS defaults, event probe and build sizes |
| Low | Delete unused paths and consolidate CLI and SDK work | Source checks and a Three.js buffer test |

## High impact

### 1. Separate permission to write from read receipts

[The test-account rule](../../AGENTS.md#L182-L190) lists two exact identities and one practice account restricted to its test room. In a drive, [`sendsReadReceipts`](../../apps/multiplexer/modules/apple/Matrix.swift#L693-L700) accepts any ID starting with `@test`. [Voice](../../apps/multiplexer/modules/apple/Matrix.swift#L897-L903) uses this check, while [text](../../apps/multiplexer/modules/apple/Matrix.swift#L360-L368), [attachments](../../apps/multiplexer/modules/apple/Matrix.swift#L871-L881) and [pinning](../../apps/multiplexer/modules/apple/Matrix.swift#L196-L202) can reach mutations without it. This is a gap in enforcement. No unauthorized activity was observed or attempted.

Use a single drive-only decision before calling a mutating operation. Check the full authenticated identity and all destination rooms, including forwards. Keep the practice account restricted to its designated room and preserve the stricter receipt rule. A user preference about receipts should never govern sending or muting. Keep ordinary interactive use unchanged. Test with a recording fake and assert zero calls for an unlisted identity, a lookalike ID, a wrong room and an account-wide practice action.

### 2. A successful sync retry must install the observers

[`startSync` and `openSync`](../../matrix-core/Sources/MatrixCore/MatrixAccount.swift#L559-L599) have two notions of readiness. The shared task clears on failure, but the service is saved before the first poll and room-list setup can throw. The next task sees a service and returns early. A client can then miss room order, search backfill, account data and receipt updates.

An isolated Swift harness ran the startup methods with a fake service. A timeout followed by a ready retry returned success with no room entries or backfill. Immediate readiness installed both. Keep the shared task to serialize callers. Let its successful completion mean ready. On failure, stop and clear the partial service before releasing the task for a retry, or resume the missing setup on that service. Exercise two concurrent retry callers and a failure during room-list setup. Require one active service and one installation of each observer.

### 3. A room switch should have one cleanup path

[`switchMerged`](../../apps/multiplexer/merge-members.contract#L62-L64) replaces the route directly. [Opening a member's direct chat](../../apps/multiplexer/new-conversation-members.contract#L42-L57) implements part of [`prepareNavigation`](../../apps/multiplexer/app.contract#L617-L630) by hand. The old edit can survive the room change and [submit](../../apps/multiplexer/app.contract#L817-L821) can pair the previous event ID with the new room. The [single pending draft](../../apps/multiplexer/app.contract#L582-L587) can also be superseded if the user types in the second chat before the 600 ms save. These are source-level risks. A successful edit in the wrong room was not demonstrated.

Reuse the existing departure actions when the underlying room changes, keeping sheet dismissal separate. Make late results check their originating account, room and visit before changing the visible composer or scroll position. [Send Later](../../apps/multiplexer/send-later-members.contract#L73-L80) compares text alone and [media completion](../../apps/multiplexer/app.contract#L1090-L1095) scrolls the current transcript. Test switching while editing, typing two drafts within 600 ms, and scheduling identical text in two rooms.

### 4. A GIF report should never delay a message

[`sendMedia`](../../apps/multiplexer/app.ts#L845-L856) awaits the provider's share POST inside the ordered send loop. With a GIF followed by a captioned file, holding only that POST let the first native enqueue through and prevented the second until release. The [composer](../../apps/multiplexer/app.contract#L823-L830) already cleared the selection. A rejected request goes through [telemetry](../../apps/multiplexer/observe-members.contract#L19-L22) without giving the user their selection back.

Preserve native ordering, first-item reply and last-item caption. Report accepted GIFs in a separate Exact mutation so the reporting request can finish independently of Send. In the original chat, offer retry only for items known to have failed before acceptance. Never replay items already queued or whose status is ambiguous. Leave delivery retries to the SDK once queued.

A second wait is optional in some callers. [Attachments](../../matrix-core/Sources/MatrixCore/SendMedia.swift#L47-L57) and [voice](../../matrix-core/Sources/MatrixCore/Voice.swift#L60-L74) repeatedly rebuild the timeline every 20 ms for up to a second looking for a local ID. [The app](../../apps/multiplexer/modules/apple/Matrix.swift#L875-L903) needs that ID for a photo thumbnail, discards it for files and ignores the voice result. Skip the matching work when the caller has no use for it. Preserve the ID-returning path for other callers and tests.

### 5. Check buffered history before waiting for the SDK

[`showOlder`](../../matrix-core/Sources/MatrixCore/MatrixAccount.swift#L840-L851) calls [`pageBack`](../../matrix-core/Sources/MatrixCore/MatrixAccount.swift#L784-L797), which [waits for a quiet period](../../matrix-core/Sources/MatrixCore/MatrixAccount.swift#L962-L972) before checking how much history is present. The SDK fetches 50 events at a time and the view reveals 20 messages. With 50 eligible messages loaded and 20 visible, an optimized Swift harness took **510 ms** to reveal the previous 20. The paginator was set to fail if invoked. This measures the method alone.

After any outstanding fill, take one snapshot and find the existing first row in it. If enough eligible rows precede it, move the boundary immediately. Reusing that snapshot also avoids computing an index against a different array from the one being indexed. Keep the wait after actual pagination because diffs arrive asynchronously. Verify a reset, hidden history after a clear, sparse events and a delayed diff. Check that the visible row stays anchored in each case.

### 6. Let the visible link card update itself

[The visible range](../../apps/multiplexer/links-members.contract#L9-L17) already limits fetches to 13 rows. The view ignores that resource's result. Instead, [both loaders watch `links`](../../apps/multiplexer/app.ts#L738-L775). A completion can re-request the Matrix transcript, resubmit a snapshot, project all rows and check every loaded URL. [The native cache](../../apps/multiplexer/modules/apple/LinkPreviews.swift#L22-L51) reads files and decodes JSON synchronously on the main actor.

With 100 distinct cached URLs, invoking the two real answer handlers against a recording native module produced a messages request, a snapshot request, 100 cache lookups and another 13 for the visible window. These are local lookup requests. Only visible misses qualify for network fetching, and [identical snapshot writes are suppressed](../../apps/multiplexer/modules/apple/Matrix.swift#L554).

Consume the visible resource's answer in the rows. Keep existing cards on initial display and offscreen, refresh only missing or expired entries, and remove the transcript's `links` watch. Preserve the one-day negative cache and clear account-scoped data on sign-out. Match the first visible key using [`presentationId`](../../apps/multiplexer/app.contract#L1775) as the list does, since an optimistic message's server ID can change. Test a completion during scrolling. The target is one updated card, no new messages request and no jump in the reading position.

### 7. End the long-press preview when the native menu closes

[The preview source](../../apps/multiplexer/app.contract#L539-L555) uses the room the user last held down. [The menu](../../apps/multiplexer/app.contract#L1444-L1478) can disappear while that target remains set. The hidden preview can keep watching the thread and links, including on Mac where the menu has no preview. On iPhone the preview builds every loaded row for a panel capped at 440 points.

Use the pinned iOS host's [context-menu dismissal event](../exact-feedback/issues/20261213-the-context-preview-example-omits-dismissal.md) to end the request. Give [the loader](../../apps/multiplexer/app.ts#L704-L709) an empty room while hidden or on Mac. Keep the selected ID for [delete confirmation](../../apps/multiplexer/app.contract#L2238). Limit preview content to what fits and skip link work it never displays. After dismissal, a new event in that room should cause zero preview reads.

## Repeated work in the app

### 8. Ask for the inbox only when the result needs room summaries

[`rooms()`](../../matrix-core/Sources/MatrixCore/MatrixAccount.swift#L176-L250) ranks joined rooms and gathers metadata, avatars, latest messages and receipts. [The 200 ms batching](../../apps/multiplexer/modules/apple/Matrix.swift#L959-L968) already combines nearby notifications. Several consumers can still rebuild the same data for one batch.

| Consumer | Work to remove first |
|---|---|
| [Labels](../../apps/multiplexer/modules/apple/Labels.swift#L7-L12) | Read [labels](../../matrix-core/Sources/MatrixCore/Labels.swift#L253-L256) first. They already start sync. With zero labels there are zero unread counts to calculate. |
| [Scheduled messages](../../apps/multiplexer/modules/apple/Matrix.swift#L758-L765) | Return immediately for an empty queue. The [minute key](../../apps/multiplexer/send-later-members.contract#L15) applies across routes. Refresh on entry, foreground and changes, keeping timed cross-device refresh while a count, bar or list is visible. |
| [Bookmarks](../../apps/multiplexer/modules/apple/Bookmarks.swift#L9-L15) | Avoid scanning all rooms solely to start sync. [The core read](../../matrix-core/Sources/MatrixCore/Bookmarks.swift#L34-L39) already starts it, but returns an empty list on failure. Preserve error reporting before changing the order. |
| [Mac notification checks](../../apps/multiplexer/modules/apple/Matrix.swift#L142-L156) | Reuse a concurrent inbox read when the scope matches. [The notification decision](../../apps/multiplexer/desktop-notifications.ts#L31-L65) needs no avatar downloads. |

Count full summary builds after one incoming message, an empty scheduled refresh and a Mac window change. Only share overlapping reads if duplication remains after the guards. Avoid a new timer-based inbox cache that could conceal unread changes.

### 9. Stop rebuilding the same timeline inside one answer

On a settled [chat opening](../../matrix-core/Sources/MatrixCore/ChatOpening.swift#L22-L37), [fill checks](../../matrix-core/Sources/MatrixCore/MatrixAccount.swift#L746-L748) build shown messages to count them. The result rows and [start-of-history check](../../matrix-core/Sources/MatrixCore/MatrixAccount.swift#L725-L732) can each repeat [full conversion under a lock](../../matrix-core/Sources/MatrixCore/MatrixAccount.swift#L997-L1005). Use a count that skips quote work for fill, then derive rows and history position from one snapshot after unread paging. Keep late replies, receipts and decryption live.

In [`threadOf`](../../apps/multiplexer/app.ts#L354-L399), compute `const runs = runsOf(m.body)` once and feed the same value to rendering and [`linkOf`](../../apps/multiplexer/links.ts#L23-L29). Keep the first parsed hostname instead of calling `siteOf` on that URL twice. Attach the cached card during the initial projection to avoid copying every row again. Start with these local changes before introducing memoization across events. Check a long room with one receipt change and count conversions per answer.

### 10. Keep contact search responsive as the query changes

[New Conversation](../../apps/multiplexer/new-conversation-members.contract#L8-L12) keys the contact request on the trimmed input. [Discovery](../../matrix-core/Sources/MatrixCore/Conversations.swift#L153-L183) and [per-login fetching](../../matrix-core/Sources/MatrixCore/Conversations.swift#L205-L246) can run again for successive characters and avatar completions. [The screen](../../apps/multiplexer/new-conversation.contract#L91-L112) hides results while loading. Load the directory once per account and screen visit. Filter immediately, keep matching rows visible, and [debounce](../../apps/multiplexer/gif-members.contract#L16) only remote lookup. Preserve exact Matrix ID entry, partial bridge failures, Retry and rejection of stale results.

On the local path, move [the empty-word guard](../../matrix-core/Sources/MatrixCore/Search.swift#L275-L287) before building rooms for ordinary text searches. Keep empty media filters and recent chats working. [Every signed-in call](../../apps/multiplexer/modules/apple/Matrix.swift#L650-L674) can also encounter a [dirty contacts read](../../apps/multiplexer/modules/apple/PhoneContacts.swift#L32-L57). Concurrent callers can enumerate the same revision while the first is suspended. Have one reader per revision, apply revocation immediately, and let unrelated commands proceed without waiting for contacts.

[Phone matching](../../matrix-core/Sources/MatrixCore/AddressBook.swift#L212-L232) scans bridge contacts for each matching phone. An optimized isolated run with 1,000 device and 1,000 bridge contacts, no rooms and 100 matching names with no matching numbers took 69-72 ms per query over four runs. A one-name control took about 1.3 ms. A prototype grouping candidates by the existing phone key and verifying with `PhoneNumber.same` took about 1.2-1.3 ms on the broad query. Confirm on representative data before indexing. Preserve country-code handling, collisions and first-match ordering.

### 11. A downloaded picture should only refresh its consumers

[The image helper](../../apps/multiplexer/modules/apple/Matrix.swift#L931-L943) deduplicates by filename but remembers only the first caller's topic. A second screen can stay blank until an unrelated refresh. Conversely, [a profile photo](../../apps/multiplexer/modules/apple/Info.swift#L19-L35) can wake [room info, members, media and expiry readers](../../apps/multiplexer/info.ts#L30-L77), including [server requests for expiry](../../matrix-core/Sources/MatrixCore/MessageExpiry.swift#L29-L65).

Keep one download and collect all waiting topics for that filename within the session. Separate image readiness from room settings. For a single profile, use the [existing member lookup](../../matrix-core/Sources/MatrixCore/ChatInfo.swift#L86-L113) where possible instead of sorting a roster to select one person. Preserve joined-member and service-account filtering. Verify one shared download updates both consumers with no expiry request.

### 12. Give transient data an end point

[`shownGifs`](../../apps/multiplexer/app.ts#L940-L959) retains full results by slug across searches. Pass the selected download descriptor with the result and drop the lookup map. [Prepared attachments](../../apps/multiplexer/app.ts#L267-L274) can survive [removal from the tray](../../apps/multiplexer/app.contract#L909). Release discarded preparations on removal or session change as soon as no active send needs them.

Measure [native timeline retention](../../matrix-core/Sources/MatrixCore/MatrixAccount.swift#L304-L355) separately. The bounded TypeScript snapshot list does not bound Swift listeners. Compare live timelines, memory and idle callbacks before and after visiting 50 rooms and returning to the inbox. Only change lifetimes if they accumulate materially. Closing every timeline on Back could disrupt pending sends, receipt tracking and quick returns.

## Website

### 13. Make readable content the default

[The hero and sections](../../website/src/styles.css#L716-L738) start transparent until [JavaScript](../../website/src/main.js#L5-L36) adds classes. A module failure can leave the main copy invisible. Use visible base styles and CSS keyframes for the hero. Drop scroll reveals if they add little, or hide pending sections only once their observer is attached. Show the [existing fallback image](../../website/src/index.html#L39-L42) until `#plane.live + .stage-fallback` hides it. This also fills the stage while the scene loads. With that default, remove the `no-gl` class plumbing and the separate test canvas. The actual renderer already has an error path.

Check reduced motion before [importing the scene](../../website/src/main.js#L38-L65). The [renderer](../../website/src/scene.js#L295-L309) is constructed even for a still frame. The minified scene chunk measured **576,310 bytes**, or **144,964 bytes gzipped** in a local build. A static hero and a resting plane at `.slot::after` would avoid it for those readers, with a visual trade-off versus the frozen WebGL scene. In a stubbed DOM, [pointer movement](../../website/src/title-flight.js#L253-L292) still changed the title plane's transform under reduced motion. Skip those handlers too. Verify with JavaScript disabled, reduced motion, blocked WebGL and a slow connection.

### 14. Let layout position the line and the title

[Route measurement](../../website/src/main.js#L15-L23) reads rectangles and writes a CSS variable on every layout size, though [only the stacked route needs it](../../website/src/styles.css#L762-L818). Draw a connector from each nonfinal item through its own height plus the gap. If the single traveling pulse matters, span a grid rail from the first row to the start of the last and animate its background. Check wrapping and zoom.

For the animated title, put the letters and plane under the same entrance transform. [The 2.2-second measurement loop](../../website/src/title-flight.js#L273-L292) then has no moving entrance offset to chase. Measure once fonts settle and on resize, write dimensions there instead of [on every placement](../../website/src/title-flight.js#L114-L126), and read pointer geometry once per frame. These are layout risks to trace in a browser. Keep the actual flight choreography if it remains part of the design.

### 15. Remove the invisible shooting stars

[`shootingStars`](../../website/src/scene.js#L226-L271) updates two original typed arrays. Three.js 0.187.0's `Float32BufferAttribute` copied them. After 600 updates at 1/60 s with the installed dependency, all 72 position and 96 color entries in the actual attributes were still zero. Both version counters reached 600. Delete this function, its setup and frame call to preserve the current visible result. If the documented streaks are wanted, write directly to each attribute's `.array` or use `BufferAttribute` with the original arrays. That would introduce a visible effect.

## Small deletions and supporting tools

These are independent cleanups. Check the Contract build and native behavior after removing props and their call-site arguments. Avoid a general-purpose helper layer for these cases.

| Location | Simplification |
|---|---|
| [Search](../../apps/multiplexer/search.contract#L14), [kind label](../../apps/multiplexer/search.contract#L100), [search bar](../../apps/multiplexer/search.contract#L129), [camera](../../apps/multiplexer/camera.contract#L27), [member page](../../apps/multiplexer/info.contract#L445) | Remove unused `widen`, `kindLine`, `SearchBar.largeText`, `CameraScreen.largeText` and `MemberPage.loaded`. Other components still use similarly named props. |
| [Search subscriptions](../../apps/multiplexer/app.ts#L607-L612) | Delete the conditional second `watch('rooms')`. The unconditional call already covers it. |
| [Chat scrolling](../../apps/multiplexer/app.contract#L1094-L1098) and [details](../../apps/multiplexer/details-members.contract#L72-L73) | Merge the two identical smooth-scroll actions. Keep the instant reduced-motion path. |
| [Initials](../../apps/multiplexer/app.ts#L118) and [info](../../apps/multiplexer/info.ts#L9-L11) | Share the existing Unicode-aware implementation. |
| [Dropped files](../../apps/multiplexer/app.ts#L414-L421) and [native UUID](../../apps/multiplexer/modules/apple/Matrix.swift#L112) | Use the pinned Exact runtime's `crypto.randomUUID()` inside the answer. Remove the native round trip and keep the batch ID parameter for deterministic staging tests. |
| [Time limits](../../apps/multiplexer/limits.ts#L15) and [the actual menu](../../apps/multiplexer/app.contract#L500-L501) | Tests exercise a TypeScript copy of `within`. Test the real Contract predicate at, before and after the cutoff, then delete the test-only copy. Keep the network deadline calculations. |
| [Optimistic timestamp](../../apps/multiplexer/app.contract#L832-L835) | Read `time.epochAtZero + performanceNow()` once when sending. The minute tick can still refer to yesterday. In an isolated overlay check this changed grouping across midnight. Keep the coarse tick for labels. |

[CLI search](../../cli/Sources/mx/main.swift#L145-L153) can skip its preliminary room list unless resolving `--chat`. [`mx watch`](../../cli/Sources/mx/main.swift#L178-L206) reads all rooms every 500 ms even for one chat. Consider coalescing [existing change notifications](../../matrix-core/Sources/MatrixCore/MatrixAccount.swift#L166) to wake the reader, with a fallback when [the room timestamp leads the timeline](../../cli/Sources/CLIKit/Runtime.swift#L168-L174). Preserve startup seeding, the ready boundary, merged chats and duplicate suppression. Measure idle calls and delivery latency before replacing the loop.

[The Mac app SDK build](../../scripts/build-matrix-sdk-macos.sh#L8-L50) and [CLI SDK setup](../../scripts/setup-cli-sdk.sh#L10-L55) both manage the same Rust checkout and generated framework, but only the CLI uses a build stamp. The CLI can clean the target immediately after an app build. Give the existing build step one owner and reuse its verified product when the commit, architecture and deployment target match. Keep separate destination staging and the header and binding checks. Exact's app directory still requires real files.

## What to keep and how to verify

Keep the windowed transcript, stable optimistic IDs, local first paint, unread-position protection, reserved media aspect ratios, account checks, inbox yields and native zoom. These solve specific problems that a new shared cache or a wholesale UI rewrite could reintroduce. The first performance checks should count work per user action. An already buffered page should require no quiet wait, a card completion should require no transcript reload, and an empty schedule should require no room summaries.

**Scope of evidence.** Review covered the app, Apple module, MatrixCore, website, CLI and shared build scripts. The local suites passed 83 app tests, 39 script tests and 21 demo tests. Nine additional checks require a simulator or distribution artifacts. The initial script run against a different adjacent Exact checkout failed the notification receiver check. The rerun used the [verified integration tree](../../scripts/setup-exact.ts#L4-L5). Run `bun test ./*.test.ts` from the app, `bun test scripts/*.test.ts` with `EXACT2` set to that tree from the root, and `uv run python -m unittest discover -s demo -p 'test_*.py' -v` from the root.

The focused probes used extracted Swift methods with fake dependencies, TypeScript answers with a recording native module, and local JavaScript and Three.js checks. The timings are isolated measurements. No account, live SDK suite, simulator, physical device or rendered browser session was used. Device frame times, memory growth, visual differences and live network latency remain unmeasured.
