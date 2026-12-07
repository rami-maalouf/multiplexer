surfaces: ios
agent: codex gpt-6.2-astra
task: diagnose a shared build that opened a third-party media picker with no results

### Rough
- a separate build directory with a symlink to the matching framework compiled rust and then stopped at “compiler input has no captured source identity” for a package manifest. this repeated the earlier source-identity finding. about a minute of compilation. using a real directory for the framework got past the check.
- the cli launch returned populated image buttons that looked empty in a simulator screenshot. both raster workers were blocked opening local icons under the build directory's capture assets. remote thumbnails never started. a normal launch of the same installed app displayed the images. about seven minutes of screenshot checks and sampling.

### Lean in
- the saved distribution receipt identified the empty default used by the shipped module. inspecting only the source and the length of the setting was enough to diagnose it.

### Needed
- development builds can leave out an optional integration. a distribution build needs a way to require its setting. the app's apple build script checks the module receipt before packaging.

### Checkpoints
- opening the picker and typing a term both returned a failure before the app made a network request.
- the same unconfigured distribution build now exits with the setting name and the setup command.
- a normal simulator launch showed live trending and search previews and staged the selected animated image. the configured distribution archive passed its packaged-setting check.
