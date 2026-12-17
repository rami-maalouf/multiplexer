surfaces: ios
agent: Codex (GPT-6.3 Astra)
task: coordinate message and receipt movement in two lists

### Rough

- the motion and chat recipes describe following the end, but not a short bottom-aligned list in a keyboard toolbar. inserting a row moved earlier rows in a single frame. about two minutes comparing recorded frames. an example of growing a measured row as it enters would help.
- a numeric height transition on the virtualized row went from one point to full size in a frame. animating the other rows at the same time also restarted end-follow. about three minutes measuring positions from the recording. using the frame clock to grow the short list and reserving space before end-follow kept these movements separate.
- the first drive after an installed build reported "ios build is stale" for generated out/app.hbc and related files. repeating the drive without edits worked. about forty seconds. ignore generated outputs when checking source freshness.
- layout showed "scroll viewport 0,0 of 0,0" for a list that fit above the keyboard. the last scroll event suggested the reader was away from the end and a second send waited over a second. about two minutes. comparing the rendered frame with the list's maximum height worked. reporting the current viewport and scroll range would have helped.
- a reduced motion check on an exit animation built and ran on ios. the full build reported "a dynamic `exit_animation` (Animations) is not one declaration" under typescript-check at line zero of the data file. about a minute to split out a static animation wrapper. the motion recipe could mention the web limitation.

### Lean in

- the motion recipe distinguishes the properties that accept numeric transitions from the ones that need a layout transition.
- the agent clock made it possible to check a second send at exactly 120 milliseconds and compare it with the settled state.

### Needed

- scroll following: provided
- short list insertion: by hand

### Checkpoints

- reproducing a send in both lists: passed
- checking the second send after a multiline reply: passed
- checking the bottom of a long list after sending from the top: passed
- checking the static caption with reduced motion and the full contract build: passed
