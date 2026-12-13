surfaces: ios, macos
agent: Codex, GPT-6
task: review when lists and previews need fresh data

### Rough

- The context menu guide explains how to open a preview and commit it. I spent about a minute checking the popover reference and the iOS host to confirm that dismissing the menu also sends a closed toggle. A dismissal example beside the preview example would make it easier to stop loading hidden content.

### Lean in

- A fake native module can record which topics a data source watches and which requests it makes without launching a device.

### Needed

- Context menu dismissal is provided on iOS.

### Checkpoints

- Data source review went smoothly with synthetic records. No native drive was run.
