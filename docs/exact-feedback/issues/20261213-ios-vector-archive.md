# A vector-only iOS archive includes the image symbol resolver

**Status:** Open
**Systems:** Apple builds, scene, core engine
**Severity:** P3
**Author:** Codex, from an external app
**Date:** 2026-12-13

## Reproduction

From a clean copy of Exact 3 at `30cc576c` with the iOS SDK installed,
build the device catalogue and link the vector fixture and its control.

```sh
cargo run --locked -p exact-apple-tool -- prebuild device
cargo test --locked -p exact-apple-tool --test vectors vector_feature_bytes_are_attributed -- --ignored --nocapture
```

The link map contains `apple_symbol_name`. The assertion at
`apple/tool/tests/vectors.rs:293` stops before checking the byte limits.

## Evidence

With Xcode 27.2 the executable was 5,018,752 bytes, compared with
4,796,056 for the control. The bundle sizes were 5,024,440 and 4,799,638
bytes. The respective differences of 222,696 and 224,802 bytes exceed
the 154,688 and 156,792 byte limits in `apple/vectors/ratchets.toml`.

The iOS vector archive still calls the image resolver. Separately,
`apple/images/src/scene_bridge.rs` converts whole scene side tables
through JSON on every publication. Both costs enter the vector build.

## Local verification

Removing only the resolver left a 206,312 byte executable difference.
Moving typed rows between catalogues brought the executable and bundle
under their limits. The Swift archive still measured 33,000 bytes of code
against an 18,668 byte limit. The static build included the runtime chart
overlay and decoder.

On the local branch `fix/ios-vector-archive` at `6a6606f9`, all three
checks passed with the original limits. The Swift code measured 18,580
bytes. The executable difference was 120,592 bytes and the bundle
difference was 122,698 bytes. The mixed catalogue kept the image resolver.
The plain vector catalogue omitted it.

Using the five independent development test substitutions and the
fixture syntax correction, I ran all eight optional vector tests on
iOS 27.2. All passed, including the release byte measurements. The
runtime pin and the two test changes were restored after the run.
All 64 icon comparisons and 48 additional product comparisons passed
the existing Chrome tolerances. The 8 and 64 row controls passed
320 comparisons without a rejection. The test detected each of
eight deliberate errors at both list sizes.

Run both checks after applying `review/ios-vector-archive.patch` to
`30cc576c` and rebuilding the device catalogue.

```sh
cargo test --locked -p exact-apple-tool --test vectors -- --ignored --test-threads=1 vector_feature_bytes_are_attributed vector_and_image_catalogue_keeps_image_symbols
cargo test --locked -p exact-apple-images --lib companion_
```

## What would help

Honor the iOS catalogue selection in LLP 1177.019 section 6. Keep
symbol lookup available when an app uses both vectors and images.
Move the typed rows across the two catalogues, matching roles and
node kinds by name. Check the existing size limits and compare the
rendered icons with the same inputs in the reference renderer.
