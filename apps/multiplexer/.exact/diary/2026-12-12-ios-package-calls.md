surfaces: ios
agent: codex
task: use standard device operations from a contract app

### Rough

- the simulator plan selected a local xcode build, which rejected a button calling writeText with "command.writeText" and "modules.send". the same happened with scheduleLocal and startAudioRecording. stopAudioRecording and takePhoto also report "completion.modules". about five minutes to isolate in five one-button apps. check the target's actual support in the plan.

### Lean in

- a native view can send a string with events.message and expose its controls without a wrapper role.

### Needed

- keep a small example that calls a device operation and checks the result on an ios simulator.

### Checkpoints

- checked the five cases against two earlier revisions and a fresh checkout.
- a local build linked the existing swift text writer and checked the grant at dispatch. a simulator button changed the system clipboard. an offline context menu copied literal message text and left the restored draft in place.
- the compiler explains that writePng needs bytes from app.ts. that is a different call path.
- a native view kept the png in swift. a second simulator app decoded it through the system paste control. a separate action copied the caption through writeText.
