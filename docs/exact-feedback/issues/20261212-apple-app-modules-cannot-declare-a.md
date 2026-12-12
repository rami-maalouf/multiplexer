# Apple app modules cannot declare a static xcframework for each target

**Status:** Open
**Systems:** Apple host
**Severity:** P2
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Evidence

Exact 3 at `79621c62`. Place an app-owned native view and a third-party static XCFramework under modules/apple. The Apple tool discovers Swift files, but the app has no way there to request the simulator or device headers and link inputs. Supplying the matching include paths, static archives and system dependencies at the final Swift invocation worked for both arm64 targets.

## What would help

Support checked per-target module dependencies. Show the resolved slice, link inputs and deployment target in the Apple plan.
