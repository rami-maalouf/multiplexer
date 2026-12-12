surfaces: ios
agent: Codex
task: keep the keyboard steady when a tap lands near a send button

### Rough

The chat recipe shows retainFocus on Send. Searching the Apple host tests for how a pressable parent handles focus took about a minute. A recipe example covering the padding around the field would help.

### Lean in

The same focus rule works on the surrounding pressable container.

### Needed

Show how to keep focus on a field when tapping the space beside its button.

### Checkpoints

- recorded the keyboard falling and rising after a missed tap
- checked all four edges, continued typing and dismissed the keyboard from the transcript
