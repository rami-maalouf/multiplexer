# Document static framework discovery for Apple native views

**Status:** Open
**Systems:** Apple host, native views, linking
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `ed529cc29`.

It took reading the SDK selection and framework discovery code in the Apple tool to find the layout for a native view with two Swift dependencies and a static C library. With a framework for each dependency in `modules/apple/Frameworks/iphonesimulator` or `modules/apple/Frameworks/iphoneos`, both builds linked without intercepting any compiler invocation.

Show one example with a matching Swift module triple and a C module map that includes its system library dependencies.
