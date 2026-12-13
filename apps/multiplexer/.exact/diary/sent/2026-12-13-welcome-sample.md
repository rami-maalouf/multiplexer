surfaces: ios
agent: Codex
task: let a new user try a fictional inbox before signing in

### Rough

- a build through a framework symlink failed with "compiler input has no captured source identity" for a package manifest. rebuilding from the same revision in a real directory worked. about four minutes. resolving the path before capturing inputs would help.
- a send passed its tree assertion while the keyboard still covered the new bubble. scrolling to the end of the row left the bottom padding under the keyboard toolbar. scrolling to the end of the padded list fixed it. about six minutes. a visibility assertion that accounts for the keyboard would have caught this.
- at the largest text size the search icon covered the start of the placeholder. a separate symbol next to a borderless search field worked. about four minutes. the built-in search field needs room for its scaled icon.

### Lean in

- the same chat rows, menus and keyboard toolbar worked with local sample data and no account.

### Needed

- full-screen presentation, a sign-in sheet, text input and list scrolling were available.

### Checkpoints

- first ios build was rough through a symlink.
- editing and running the signed-out flow was smooth.
- driving the app needed real keyboard screenshots in addition to tree checks.
