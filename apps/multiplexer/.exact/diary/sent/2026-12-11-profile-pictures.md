surfaces: ios
agent: Codex
task: open profile pictures in a full-screen viewer

### Rough

The clean simulator build spent over a minute compiling the host before the first tap. Reusing the built fixture for subsequent comparisons avoids repeating the wait. A shared compiled host for data-only fixtures would help.

With a mismatched installed clipboard package, the contract compiler reported an origin schema error. Switching to dependencies matching the pinned compiler took about a minute. An explicit version check would help.

A native header on a dark viewer drew its title in black in light mode. The screenshot caught it. Replacing it with a safe-area row took about a minute. A header that honors the route color scheme would help.

### Lean in

The navigation stack keeps the profile available behind a full-screen picture.

### Needed

A standard zoomable image view with a preview while the larger file downloads.

### Checkpoints

- prepared a simulator fixture with direct chats and group members
- verified one-tap opening and closing in both appearances
- checked initials, the largest text size, clipboard contents and recovery after a failed media request
