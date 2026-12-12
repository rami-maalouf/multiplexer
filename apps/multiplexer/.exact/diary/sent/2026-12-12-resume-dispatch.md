surfaces: ios
agent: codex
task: trace a drag after a foreground transition

### Rough

The observer is itself a gesture recognizer. When recognition stopped, it logged the transition but no attempted drags. About five minutes went into adding a separate trace around window event dispatch in an isolated device build. A way to trace a contact before and after native dispatch without adding a recognizer would help.

### Lean in

The window receives touches before the gesture recognizers decide what to do.

### Needed

A device trace that distinguishes missing input from a drag that leaves the list still.

### Checkpoints

- checked the return through the Home screen icon on a simulator
- verified that the first post-return drag moved in an isolated phone build
- corrected a trace attribution after finding two installations on the same phone
- confirmed movement on all four returns in the updated original installation
