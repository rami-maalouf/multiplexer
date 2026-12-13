surfaces: ios
agent: codex
task: use standard device operations from a contract app

### Rough

- the simulator plan selected a local xcode build, which rejected a button calling writeText with "command.writeText" and "modules.send". the same happened with scheduleLocal and startAudioRecording. stopAudioRecording and takePhoto also report "completion.modules". about five minutes to isolate in five one-button apps. check the target's actual support in the plan.
- a standalone app declared host.ios.minimumOS 17.0. swift still reported "UIContentUnavailableConfiguration is only available in iOS 17.0 or newer". the host passed an ios 16 target. about two minutes to reproduce with one view. the local build rewrote the target before calling swift. use the manifest minimum for both the compiler and the bundle.
- a native view app set four purpose strings in apple.permissions. the build succeeded and the resulting plist had none. about two minutes to reproduce. the app had to add them before signing. include the declared device descriptions when linking the native view.
- opening a reminder after termination briefly reached its chat and then restored the saved settings route over it. there was no diagnostic. about ten minutes to isolate with a saved detail instead of the initial screen. give the explicit destination priority over restoration.
- the development build stopped at "W1 seed patch for ImageView.swift (seeds []) expected 1 anchor match, found 0". about two minutes to find two stale anchors after an image and a keyboard change. check every affected test patch against the swift sources before merging.
- a newer focus change led to "W1 seed patch for ApplierTake.swift (seeds [\"presents-dialog-before-apply\"]) expected 1 anchor match, found 0". about a minute to isolate three more mismatches in a standalone development build and the source check. narrow the replacements to the statements under test and move the focus case with its handler.
- the apple vector test stopped at 'fixture hook "  view\n    svg": expected one anchor, got 0'. about two minutes to find the old block syntax in both the test app generator and its comparison page. run the fixture check during syntax migrations even without a simulator.
- after the navigation search change, the source test said "applier has 10052 lines, ceiling 10000". about two minutes to compare with clean upstream, which already counted 10046 against 9500. check the formatted source totals when a swift file lands and explain any budget adjustment alongside that change.
- a header search build tripped "contains process state: static var", "assertion failed: prep_pos < ctrl_pos" and "a field row is never paired". about eight minutes to isolate a computed key, an early search update and a search helper in generated code. scope each check to the code it protects.

### Lean in

- a native view can send a string with events.message and expose its controls without a wrapper role.

### Needed

- keep a small example that calls a device operation and checks the result on an ios simulator.

### Checkpoints

- checked the five cases against two earlier revisions and a fresh checkout.
- a local build linked the existing swift text writer and checked the grant at dispatch. a simulator button changed the system clipboard. an offline context menu copied literal message text and left the restored draft in place.
- the compiler explains that writePng needs bytes from app.ts. that is a different call path.
- a native view kept the png in swift. a second simulator app decoded it through the system paste control. a separate action copied the caption through writeText.
- a real notification opened the intended conversation over settings from suspension and after termination. a single back action reached the inbox each time.
- a native view using an ios 17 api compiled with the declared minimum. both device and simulator executables and plists reported 17.0 and both bundles included the four declared purposes before packaging.
- after updating the two test patches, the development build compiled again and all 240 test cases matched.
- repeated the check after the field focus changes. a clean checkout failed before any app code was added. updating only the five test substitutions restored all 240 cases.
- the vector reference failed on a clean checkout without the app. updating the generated contract blocks made the six regular checks pass, including 8 and 64 icons.
- the narrower checks still caught a reversed button update and a field hook added to row recycling. the ownership rule stayed in place.
