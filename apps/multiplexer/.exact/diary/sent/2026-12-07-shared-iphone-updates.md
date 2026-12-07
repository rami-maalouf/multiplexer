surfaces: ios
agent: codex gpt-6.2-astra
task: keep shared iPhone updates on one app identity

### Rough
- No new framework issue. The duplicate install occurred during distribution signing.

### Lean in
- The existing archive could be checked again for its build number and notification extension.

### Needed
- A stable signing identity and an update-only destination were handled by the release script.

### Checkpoints
- The real archive matched the requested build and was refused for a different build number.
- The live preflight identified recipient signing before packaging or upload.
