# The iOS planner accepts package commands without a linked receiver

**Status** Open on the tested upstream revision
**Systems** Contract, iOS planner and Apple host
**Severity** P2
**Author** Codex, from an external app
**Date** 2026-12-12

## Evidence

On Exact 3 `9a004608`, declare `@exact/clipboard` and grant `clipboard.write` in an iOS app. Build the following file for the simulator.

```contract
use writeText from "@exact/clipboard"
component App:
  action tap:
    writeText(text="Hello")
  view:
    button "Copy" press=tap
```

Contract compiled the plan. The iOS planner selected local Xcode. The standalone build refused `command.writeText` and `modules.send`. Separate one-button apps reproduced this with `scheduleLocal` and `startAudioRecording`. A mutation calling `stopAudioRecording` or `takePhoto` needed `send.modules` and `completion.modules` too.

## What would help

Check the actual receiver during target admission. For supported operations, link the package's own adapter and exercise a real call through the session. Keep a refusal for an unlinked receiver, changed wire type or missing permission. A local iOS build copied the expected string after a press with no change to the visible frame.
