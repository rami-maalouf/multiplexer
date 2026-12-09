surfaces: ios
agent: Codex
task: measure interactive back navigation with a populated list

### Rough

The iOS build rejected a clipboard package's origin declaration when the
installed packages came from a different framework revision. Matching the
packages to the compiler fixed it. The diagnostic named the declaration,
but a package/compiler version check would have saved a rebuild (about a minute).

An aliased framework checkout then failed with "compiler input has no captured
source identity" for a package manifest. A sibling worktree at its canonical
path built successfully (about two minutes to prepare and rebuild).

A windowed list requires one direct keyed loop. Keeping a fixed header above
a scrolling pinned group took a separately measured header and a first item
in the window. A fixed header slot with a measured inset would have saved
layout and gesture checks (about ten minutes).

After switching from synthetic to production data, verify reported "ios build is
stale" for the baked inputs. An explicit iOS build before verify repaired the
receipt. A verification run that refreshes those artifacts itself would have
saved one run (about half a minute).

### Lean in

The app's data sources can supply synthetic rows to the native stack.

### Needed

- interactive navigation: provided

### Checkpoints

- iOS build: rough (package version mismatch above)
- native drag and cancellation: smooth
- light and dark appearance and accessibility text sizing: smooth
