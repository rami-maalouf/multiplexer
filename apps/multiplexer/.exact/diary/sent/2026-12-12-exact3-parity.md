surfaces: ios
agent: codex
task: port a chat app with a third-party native library

### Rough

- the current compiler still reports six unavailable imports and eight missing exports in a full migration. about two minutes to repeat and compare the reports. keep a target-specific inventory next to migrate.
- the native views recipe describes a protocol with measure and apply. the app-owned host actually registers an ExactNativeInstance subclass through ExactNativeFactory. about two minutes reading the tool test and host. show both APIs separately.
- native view discovery accepts swift sources but no xcframework link inputs. a prebuilt library needs include and link arguments on the final simulator invocation. expose a checked per-target library manifest.
- the simulator plan passed but the standalone link failed. the scene uses controlchange, hoverenter and hoverleave where the native host spells them in camel case. the single-argument retireNativeView shadows a generated two-argument hook. about three minutes to isolate. compile a real app-owned native view against the emitted scene in CI.
- a simulator button received a tap, but events.message did not change a bound string or push a route. about three minutes to reduce this to a constant assignment. the captured native input list in engine/core-engine/src/submit.rs omits Message even though input.rs handles it. role="group" made the native controls visible to accessibility.
- navigationBar set to none allowed a custom header but an edge swipe stayed on the second route. added a horizontal leading-edge recognizer that calls back through change. a native scroll view and a hidden bar need a gesture test together.
- a local notification tap reached the app when it was suspended, but opened the initial route after termination. the scene reads urlContexts and userActivities and does not pass options.notificationResponse to the module. about three minutes to isolate with two timed taps. expose launch responses through a typed hook.

### Lean in

- a native view has a session-scoped module and can send a string event back to contract.

### Needed

- a complete third-party native library example including simulator linking.

### Checkpoints

- ran both full import checks on 56 contract files.
- built and launched a three-route native app in the simulator and linked its unsigned arm64 device build.
- verified two-way encrypted delivery with two clients on a disposable local server.
