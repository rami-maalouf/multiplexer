# Cold notification launches do not reach the initial route

**Status:** Open
**Systems:** Apple host
**Severity:** P2
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Evidence

At Exact 3 `79621c62`, schedule a local iOS notification for a specific destination. Tap the banner with the app suspended. A native notification delegate receives the response and the route opens. Repeat after terminating the app and confirming the process exited. The same banner opens only the initial screen. In apple/swift/App.swift the scene's connection code reads user activities and URL contexts. It never forwards the notification response to an app-owned module.

## What would help

Offer a startup callback for notification responses. Queue the payload until the module and session are ready and deliver it once. Cover both a cold start and a suspended process in the Apple integration suite.
