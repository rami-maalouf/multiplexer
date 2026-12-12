surfaces: ios
agent: codex
task: protect scrolling when returning from the home screen

### Rough

A foreground trace showed an enabled list and a failed pan across a Home transition. The gesture observer recorded the interrupted contact, then missed the next attempted drags. An ordinary simulator swipe from the same position scrolled the list without leaving the app. About five minutes went into distinguishing this from an actual Home swipe and checking the window’s touch dispatch. A lifecycle test should verify that the system really backgrounded the app.

### Lean in

The shared window can keep a Home swipe out of the list beneath it.

### Needed

A native test gesture that goes Home and resumes the same process.

### Checkpoints

- compared interrupted contacts in an inbox and a transcript
- checked the first drag after returning to lists, a presented sheet and a conversation with its keyboard open
- checked that regular taps near the bottom controls still reach them
