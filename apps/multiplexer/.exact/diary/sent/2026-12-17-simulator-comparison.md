surfaces: ios
agent: Codex (GPT-6.3 Astra)
task: compare two native simulator builds with a local screen capture tool

### Rough

- a simulator build launched locally, but expo explore rejected it with "is an iOS device build; it cannot run on a simulator." the executable reported IOSSIMULATOR. the development bundle omitted both DTPlatformName and CFBundleSupportedPlatforms. about a minute to isolate. adding the simulator platform metadata to a copy and signing it again let the same executable run through the capture tool. please emit the selected apple platform in the generated plist.

### Lean in

- the unmodified simulator executable worked in both the local driver and the screen capture tool.

### Needed

- apple simulator packaging: by hand

### Checkpoints

- five screens captured in each build with the same replay text.
