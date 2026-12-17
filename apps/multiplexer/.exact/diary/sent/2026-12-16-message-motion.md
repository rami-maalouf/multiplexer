surfaces: ios
agent: Codex (GPT-6.3 Astra)
task: coordinate composer, transcript and receipt animations

### Rough

- an ios build through a framework symlink failed after about a minute with "compiler input has no captured source identity" for packages/child-process/exact.json. copying the same source tree to the expected relative path passed that step. canonicalizing both paths before comparing would help.
- a trailing typing view failed with "a virtualized list initially supports exactly one direct `for`". about two minutes to move it into a keyed marker row. a trailing slot would avoid copying a message and treating an empty list separately.
- the motion recipe does not say whether an in-page shared element scrolls its target into view. reading the apple flight implementation took about a minute and showed an immediate scroll that would interrupt smooth following. document this next to sharedElement.
- after replacing a fixture, agent ios rebuilt and then refused to drive with "out/app.plan changed since ... receipt.json was built". a retry with identical sources worked after about 30 seconds. exclude generated plans from the receipt inputs.
- on a short phone the header intercepted the first row. layout showed its top at 0 and the list's scroll port at -42. a zero-height sibling gave them one origin. about three minutes checking inset behavior. a readable safe area in a navigation route would help.
- the agent refused a swipe with 'unknown word "swiperight"'. the alternate menu action reached the same destination. about two minutes checking gesture injection. a recognized swipe event would let a test cover the action independently of touch recognition.
- standalone typescript reported ts2305 for clipboard and notification functions because their packages export json. about a minute writing temporary test declarations. generate package types alongside the contract types.

### Lean in

- the motion recipe explains which timing functions are available for keyframes and transitions.
- the agent clock made it easy to check that cancelling a reply kept a draft.

### Needed

- scroll following: provided
- reduced motion: provided
- keyboard toolbar geometry: by hand

### Checkpoints

- ios build: rough (source identity above)
- driving the app: rough (generated inputs and swipe above)
- testing the data entry point: rough (package declarations above)
- verifying the ordinary build: rough (generated inputs above). all 20 native tests passed on retry.
