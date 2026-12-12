surfaces: ios
agent: Codex
task: keep the transcript still while late unread information arrives

### Rough

The first simulator build of a native fixture spent 82 seconds in Cargo and 74 seconds in the Swift package build, partly overlapping, before compiling the app modules. Reusing the same build directory for the comparison avoids starting over. A reusable native fixture runner would shorten this loop.

### Lean in

The transcript can follow the end independently of explicit keyed navigation.

### Needed

A documented pattern for placing a chat on first display without moving the reader on later refreshes.

### Checkpoints

- prepared an isolated simulator with a delayed unread response
- reproduced a delayed jump from the newest message to the unread divider
- verified that a cached conversation stays at the bottom or at a manually chosen position
- checked that a cold opening still places the first unread message in view
