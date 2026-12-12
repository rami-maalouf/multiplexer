surfaces: ios
agent: codex
task: trace interrupted drags and check migration to the next apple host

### Rough

- a return trace stopped naming recognizers after eight drags. a later vertical stall logged only an enabled idle list. about five minutes of log and host inspection. keep the first stalled gesture independently of the sample budget, including its state after dispatch.
- after contract migrate on the full source, the ios target reported contract-use-standard-unavailable for capture, camera, speech recognition, recording and in-app browser. clipboard and notification exports also differed. about five minutes to separate syntax migration from native availability. report these gaps together before rewriting.
- a fresh simulator build took several minutes. reusing a target directory from a different location failed with missing unit dep-info. building in place worked. a relocatable cache or a clean rebuild hint would help.

- an isolated migrated screen compiled for ios. apple admission then refused mask_image, background_image, layout_transition and value.style.font_size. after simplifying those, two passing builds launched into errors about popover commands and menuitemradio. about seven minutes to get a usable comparison with a dialog and plain buttons. validate these controls before linking.
- a probe on the presenting viewport did not see sheets. following the dialog host first missed a navigation modal. about three minutes to trace the mount and attach the same passive observer there. a session-wide gesture trace would help.

### Lean in

- the return trace shows which gesture was active when the app left the foreground.

- an ordinary button inside passive glass keeps its tap target without starting the window pan on an interrupted search press.

### Needed

- keep scroll gestures independent of decorative glass.
- check native package support before rewriting source.

### Checkpoints

- compared a physical device trace with interrupted simulator drags on synthetic rows.
- verified that the modal trace sees movement independently of the list underneath.
- a reduced native screen scrolled across four app switches. the full migration remains blocked.
- a test-only window pan blocked the ninth drag. the trace named it and distinguished an in-flight pan from one still active after dispatch.
- the current host passed sixteen native tests and the light, dark and largest text checks.
