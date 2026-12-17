surfaces: ios
agent: Codex (GPT-6.3 Astra)
task: preserve rapid edits and verify replies on the original screens

### Rough

- the first two simulator bursts kept the full message despite queue refusals. a third lost 82 of 114 characters. isolating the captured text entry took about five minutes. a synchronous test then reproduced the refusal at edit 17. keep each accepted change in order until the editor and the model agree.
- the keyboard closed when the temporary outgoing bubble disappeared. both a focused reply and a regular send lost the editor after the handoff. about six minutes of recording and testing isolated the conditional sibling before the field. keeping a permanent empty overlay around that sibling preserved focus. keep a mounted editor active when an unrelated sibling disappears.
- a second queue on the host made resize ordering and password masking harder to preserve. two new regression tests caught the problems in that prototype. a few minutes of following the native posting paths showed that keeping the edits in the existing queue preserved both.

### Lean in

- the platform input contract spells out what the editor should show while edits are still waiting.
- the native turn recorder let a test check what the field handler saw on every edit, including the final one.

### Needed

- a standard controlled field test with a burst longer than the input queue, immediately followed by submit
- an installed keyboard test that checks the first responder after a conditional animation ends

### Checkpoints

- reproduced the problem on an installed simulator build and in the native input tests.
- verified edit order, submit, resize, capture privacy and bounded memory with native tests. checked the keyboard after both sends on a simulator.
