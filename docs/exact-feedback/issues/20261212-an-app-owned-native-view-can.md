# An app owned native view can pass the plan and fail to compile on Apple

**Status:** Open
**Systems:** Apple host
**Severity:** P2
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Evidence

Exact 3 at `79621c62`. Build an iOS app that registers a factory in modules/apple. The iOS plan succeeds. The standalone Swift compilation fails on SceneNativeEvent.controlChange, hoverEnter and hoverLeave. The scene spells these controlchange, hoverenter and hoverleave. The host’s single-argument retireNativeView also shadows a generated two-argument hook. Local forwarding members for all four references allowed the same app to compile and run on the simulator. The device link then passed as well.

## What would help

Exercise the actual Swift compilation in the native view fixture. Use a shared spelling for emitted cases and qualify the global hook.
