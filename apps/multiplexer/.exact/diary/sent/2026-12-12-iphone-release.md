surfaces: ios
agent: Codex
task: verify an iPhone archive before a shared release

### Rough

After the Swift package reported completion the archive log stayed quiet for over a minute. Checking active compiler processes confirmed that native compilation was still running. A progress line naming the next stage would have saved that check.

### Lean in

The archive can be checked locally before publishing.

### Needed

Show which native build stage is still running after the package build completes.

### Checkpoints

- matched the application sources to the simulator verification run
- ran the app and publishing tests from the release checkout
