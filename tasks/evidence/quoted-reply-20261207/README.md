# Unread chat to quoted reply

Open the unread agenda chat, long-press the incoming message with the long link, choose Reply, type “Confirmed. I’ll bring the updated agenda.” once, and tap Send. The receiver verified that the outgoing event’s `m.in_reply_to.event_id` points to the seeded agenda.

The original `2067203` build and the variants ran on Expo iPhone 17 simulators with iOS 26.5. Both agents started from the original app artifact and identical synthetic conversations on separate isolated Synapse servers. Expo local egress forwarded the fixture port to the Mac. Mux used its real Matrix login, sync and send paths.

## Send feedback

| Build | Actions | Backtracks / re-entry | Visible Sent after the controller tap | Replay |
| --- | ---: | ---: | ---: | --- |
| Original | 5 | 0 / 0 | 1.55 s | [Before](ux-before.mp4) |
| UX only | 5 | 0 / 0 | 0.95 s | [After](ux-after.mp4) |

Receipt times are illustrative samples from one recording per build, using the controller gesture marker and sampling frames every 50 ms. A separate run paused the isolated server for six seconds and verified **Sending…** without a checkmark until acknowledgment, followed by **Sent** and receiver verification. [Delayed-server replay](ux-pending-recovery.mp4) · [Raw UX readings](ux-measurements.json)

## Timeline wait and warm-flow timings

The first uncached room showed a spinner after the navigation began. The server recorded 2 ms of handling for its members request and no pagination HTTP request during that opening. The remote Time Profiler capture failed to flush. In a standalone probe of the actual Swift wait method, the fixed 100 ms sleeps overshot the configured 150 ms quiet period. Scheduling against the quiet deadline preserved the quiet period and cap. The probe used two warmups and five measured runs per scenario. [Original probe](settle-baseline.json) · [Performance-only probe](settle-candidate.json)

| Swift wait case | Original median (range) | Performance-only median (range) |
| --- | ---: | ---: |
| 150 ms quiet period | 211.7 ms (206.6–217.2) | 152.0 ms (150.2–157.3) |
| Diff after about 80 ms | 313.1 ms (310.6–325.4) | 239.4 ms (233.3–241.9) |
| 190 ms total cap with late diff | 209.1 ms (202.4–210.6) | 194.8 ms (190.3–195.3) |

The independent performance-only build left the original receipt UI in place. Both warm build series used one room, two warmups, five measured replies, a 650 ms hold and the same 41-character reply typed with a 75 ms configured inter-character delay. After a selector missed the target on the candidate, the candidate hold used a coordinate derived from the visible bubble. All measured replies passed receiver verification. [Original replay](performance-before.mp4) · [Performance-only replay](performance-after.mp4) · [Original runs](baseline-summary.json) · [Performance-only runs](candidate-summary.json)

| Warm video metric | Original median (range) | Performance-only median (range) |
| --- | ---: | ---: |
| Inbox tap to readable agenda | 618 ms (593–637) | 653 ms (610–665) |
| Reply tap to visible quote | 573 ms (527–613) | 534 ms (498–631) |
| Send tap to visible outgoing reply | 390 ms (296–438) | 404 ms (156–425) |
| Send tap to visible Sent | 1,175 ms (1,088–1,238) | 1,196 ms (963–1,204) |
| Inbox tap to visible Sent | 18.80 s (18.77–19.19) | 18.67 s (18.40–18.80) |

The warm runs overlap and do not establish a whole-flow speedup. Their elapsed times include the controller, scripted typing and animations. The standalone Swift probe establishes the scope and size of the reduced quiet wait.

## First open of a chat

Each build opened five fresh rooms. Each room had the same 22 filler messages marked read and one new agenda message. We sampled the first readable transcript in each recording at 50 ms intervals from the controller tap. The original median was **0.95 s** (0.90–0.95 s). The performance-only median was **0.85 s** (0.80–1.25 s). The iPhone model, OS and fixture matched, and the cloud workers were different. The slow candidate run and overlapping conditions limit the precision of the observed app-level difference. The two recordings are representative median runs. [Original cold open](cold-open-before.mp4) · [Performance-only cold open](cold-open-after.mp4) · [Original readings](cold-baseline-measurements.csv) · [Performance-only readings](cold-candidate-measurements.csv)

## Combined verification

With both changes installed, the full flow completed and the receiver confirmed the exact quoted event. The cloud controller observed **Sent** in the conversation. The combined contract check reported zero errors, 75 Bun tests passed, and local iOS verification passed 14 native tests and checked 16 screens at the largest text size. The separate in-chat capture confirmed the largest text size in dark appearance. [Combined replay](combined.mp4) · [Receiver check](combined-verification.json) · [Native verification](native-verification.json)

Chat testing used the isolated Matrix fixture and Expo Simulators. Production bridge behavior, physical-device timing and Mac UI are outside this evidence. The recordings contain synthetic test data.
