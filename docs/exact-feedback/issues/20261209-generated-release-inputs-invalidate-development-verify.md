# Release outputs invalidate development verification

**Status** Open
**System** Apple drive build freshness
**Severity** P3
**Date** 2026-12-09

Start iOS verification against a current development app. Build the release version for the same simulator during the tests. The authored tests pass, but check and relaunch refuse the development bundle because `target/aarch64-apple-ios-sim/release/build/.../out/schema.rs`, `format.rs` and `baked.rs` changed. Product sources stayed identical across those two builds.

A development receipt should track inputs that contributed to its binary and exclude generated outputs for other build profiles.
