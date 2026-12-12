surfaces: ios
agent: codex
task: package a verified scroll change for an existing preview

### Rough

The optimized Rust build finished in 95 seconds. The archive was still compiling Swift after that milestone. Checking compiler processes took about a minute across the build. A named stage for the remaining native compilation would help.

### Lean in

The same patched Apple host can be used for simulator tests and the release archive.

### Needed

Show the current compiler stage while packaging a native release.

### Checkpoints

- matched the tracked app inputs against the verified simulator sources
- ran the app and publisher tests in the release checkout
