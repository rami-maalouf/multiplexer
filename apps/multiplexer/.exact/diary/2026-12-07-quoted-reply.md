surfaces: ios
agent: codex gpt-6.2-sol
task: compare two independent improvements to opening an unread conversation and sending a quoted reply

### Rough
- the checkout resolved a newer framework revision and `ios --no-install --json` stopped with `rename app.tamber to app.forma`, without naming the project’s framework mismatch. the pinned integration in a separate workspace keeps the original inputs. about two minutes to diagnose.
- the same `--json` invocation failed on the pinned revision with `ios: unknown flag --json`. the plain `ios --no-install` command accepted it and started the build. under a minute; the build artifact has to be read from prose on this revision.

- an isolated worktree reached `contract build` with `EXACT2` set, but a declared package was still missing because its file dependency resolved relative to another root. about a minute before moving validation to the prepared workspace. a single resolved framework root for the launcher and package lookup would avoid it.

### Lean in
- the existing receipt row could show pending and confirmed text from the same data projection without an extra timer.

### Needed
- optimistic message rows and accessible receipt text: provided.

### Checkpoints
- a separate checkout reproduced the pinned integration's documented git tree.
- pinned compiler, native build and installed variant: smooth after selecting the pinned integration.
- native verify: smooth, 14 tests passed.
