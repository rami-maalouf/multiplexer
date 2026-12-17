surfaces: ios, macos
agent: Codex (GPT-6.3 Astra)
task: run an existing apple app on the current upstream framework

### Rough

- the migration tool rewrote all 63 files. the ios compiler then reported 15 errors, starting with "standard module" and "is not available" for media capture. eight named clipboard and notification exports were missing and the new compiler requires a clipboard grant. about three minutes to audit. a versioned mapping of old exports to their replacements would make the checklist actionable.
- the app using native views passed the ios plan but the native build failed with "value of type 'ExactModuleContext' has no member 'takeLocalNotificationLaunch'". that method came from a local host addition. about two minutes to identify how to register with the notification center on an unmodified host. a documented cold launch response handoff would help.

- the first packaged build failed the app check with "the Exact 3 host did not apply UIStatusBarHidden from app.json". the development plist also lacked all four usage strings. about two minutes to apply the manifest to the copied bundle and check it before signing. a warning when a host ignores permission declarations would help.
- finding the supported native linker path took about three minutes reading the apple tool source for sdk and framework discovery. placing static frameworks inside the per-sdk directory removed the need to intercept the compiler. a documented swift module and c header example would have saved that search.

- the macos build plan returned success while the source check failed on the first unavailable module. about one minute to confirm the difference and record both results. identifying the unchecked stages in the plan would prevent a false positive.

### Lean in

- the stock apple host linked a swift package and its native dependencies from per-sdk static frameworks.
- the two repository histories and the separate checkout instructions in the migration guide were clear.

### Needed

- module migration: by hand

### Checkpoints

- checking the original app after syntax migration: blocked by imports
- adding the clipboard grant left 14 unavailable imports or exports on each apple target.
- the native view port built on the unmodified host for both simulator and device. the simulator opened a sample conversation, focused its replies and presented audio controls.
