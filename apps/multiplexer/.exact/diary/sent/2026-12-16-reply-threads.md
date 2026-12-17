surfaces: ios
agent: Codex (GPT-6.3 Astra)
task: open and navigate focused replies and show independent receipts

### Rough

- the chat recipe covered following the end but not how to bound a second list above a keyboard toolbar. about two minutes searching for scroll-start and max-height in the agent reference. i used the displayed field position from a native call. a keyboard-adjusted viewport or example would help.
- the first agent ios drive after a clean ios launch printed only "ignoring RUSTUP_TOOLCHAIN" for over three minutes. checked the process list to discover a separate quiet cargo build of exact-js-bake. printing the build stage when this starts would distinguish compilation from waiting for the device.
- the first drive after an installed build reported "ios build is stale" for generated app.hbc, app.plan and module.rs. retrying the identical drive worked. about twenty seconds. compare authored inputs separately from generated files.
- a send requested scrollIntoView in the same action that inserted a new row. in a list with 28 replies, the newest item remained offscreen. about a minute comparing screenshots. waiting until the row was present before scrolling fixed the timing. the chat recipe could call this out for optimistic inserts.

### Lean in

- the compiler gave a precise fix for a missing shape import, including the updated use line.
- scrollIntoView explained the literal id requirement. two branches select the active list.

### Needed

- virtualized message rows: provided
- keyboard toolbar geometry: by hand

### Checkpoints

- projecting message data: passed
- first simulator drive: rough (quiet build and generated inputs above)
- testing the focused conversation: rough (scrolling to the inserted row above)
- checking long messages, voice messages, light and dark mode and a smaller phone: passed
