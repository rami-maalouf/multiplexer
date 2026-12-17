surfaces: ios
agent: Codex (GPT-6.3 Astra)
task: move existing chat contracts onto the new host without rewriting the screens

### Rough

- after migrating 63 files and adapting missing system imports the compiler still reported "textarea has no attribute" for key and "was retired in Contract Slate" for record copies. about three minutes to isolate the extra errors. extending migrate to include keydown and record updates would help.
- finding the versions and install layout for the native typescript toolchain took about a minute of source and macos proposal searches. add the pinned esbuild and tsc setup to the apple getting started guide.
- the full app compiled with zero source diagnostics. the ios host then reported 73 errors, including "ios host does not admit" for paste and layout transitions. the apple tool stopped on a date picker and a list of style ids. about four minutes to compare results. run the ios feature check during migration and report file names there.
- a standalone typescript import of the stock clipboard png operation reached "ios host does not admit `modules.send`". about two minutes to isolate. a local provider compiled. list support by target next to the exported operation.
- the native module context no longer exposed the session view or changes and file roots. about ten minutes to replace them with a mounted anchor, a stream and scoped native paths. a migration recipe for an existing native module would help.

### Lean in

- the replacement syntax appears directly in both diagnostics.
- the native typescript checker verified the shapes for all 91 data functions.

### Needed

- automatic conversion for record updates and text area key events

### Checkpoints

- verified the same fourteen initial import diagnostics on a fresh checkout of the new default branch.
