surfaces: ios
agent: Codex
task: verify a clean iPhone release

### Rough

The first verify on a clean project built for 210 seconds, then refused to drive it with “ios build is stale” for its own generated schema.rs, format.rs and baked.rs. Repeating verification with unchanged sources reached the tests.

### Lean in

The verifier names which generated files caused the freshness check to fail.

### Needed

Record the final build outputs before testing the newly built app.

### Checkpoints

- compiled the contract and ran the application tests in a clean copy
- kept simulator and device builds in separate directories
