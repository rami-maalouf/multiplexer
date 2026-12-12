# The native view recipe describes a different Apple registration API

**Status:** Open
**Systems:** Apple host
**Severity:** P2
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Evidence

Exact 3 at `79621c62`. Follow contract/reference/docs/recipes/native-views.md to register an app-owned iOS view. The recipe describes a measure/apply protocol. The standalone Apple host expects an ExactNativeFactory and ExactNativeInstance subclass. Reading apple/tool/src/build/native_views.rs and the host was necessary to find the registration entry point.

## What would help

Show the smallest complete app-owned iOS view, including its Contract declaration, implementation, registration and a tested callback.
