surfaces: ios
agent: Codex (GPT-6.3 Astra)
task: preserve the original chat screens on the current ios host

### Rough

- the contract source check passed but the ios check rejected 73 findings again on the new tip. the standalone build listed a date picker and numeric plan ids. mapping the ids and finding supported keyboard, size and visibility mechanisms took about three minutes. include a supported alternative next to each originating control and name its source file.
- after the ranged errors were gone, the linker reported eleven computed styles and one region with no source locations. about six minutes of narrowing copies uncovered implicit disabled button colors, svg fills and interpolated animation delays in sequence. show the binding sites on this second check too.
- a local view event accepted only a single payload. the handler error appeared at the root when wiring a waveform. it took about two minutes to move the inputs into one value. describe this restriction on the event declaration.
- the headless test retained a closed dialog's children and did not emit close for commandfor after clock settle. after about two minutes we limited that test to the state changes. document how to verify dismissal on a native host.
- the simulator build passed, but every data source failed before its first native call. running the bundled bytecode in the same engine revealed “unknown unicode property” for emoji presentation. after about three minutes we expanded the property ranges at build time. catch module initialization failures in the build or surface the runtime error in development.
- the ios host reported missing network images even though the svg files were in the bundle. glass was also clear with white text after migration. converting the bundled vectors to png and changing tint color to glass tint took about two minutes. warn about unsupported image formats and ignored tints.
- a fullscreen column showed a back button next to done. checking the route projection took about two minutes. declaring fullscreen on the route hid the heading and left a nested editor under the keyboard. keeping a regular stack and moving the original controls into the page worked. flag ignored column presentation settings.
- rapid simulator typing reported “native input QueueFull” and “post shown QueueFull”. one run kept only 32 of 114 characters after eight seconds, with 82 refusals. reproducing this and checking paced input took about six minutes. keeping the last edit until it can be accepted would protect the draft.
- the third line in a growing field could disappear while accessibility still reported all the text, even when typing slowly. using native line metrics instead of 1.25 fixed it after about two minutes of comparison. test height rounding with a third line and vertical padding.
- each source ran with fresh module state. a send passed the mock tests, but the next timeline call could not see it in the native runtime. two independent media calls also selected the same temporary path. reproducing this took about three minutes. document the lifetime and test two real calls against a single native provider.

### Lean in

- the admission report grouped repeated uses of the same command.
- checking two toolchain revisions against the same source produced the same findings.
- the ios check accepted an explicit pulse delay for each of the three typing dots.
- replaying the installed plan and bytecode together reproduced the launch failure without an account.

### Needed

- a complete apple example with a bottom composer and a multiline text editor that accepts file paste

### Checkpoints

- reproduced both the ios check failure and the simulator build refusal.
- the source compiler and ios host now both accept all the original screens in a temporary tree.
- linked all six local providers and ran the original composer in the simulator.
- compared the main and focused conversations with synthetic data, including distinct read and delivery labels.
