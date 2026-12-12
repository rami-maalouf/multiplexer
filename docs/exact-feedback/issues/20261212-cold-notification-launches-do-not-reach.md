# Cold notification launches do not reach the initial route

**Status:** Open
**Systems:** Apple host
**Severity:** P2
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Evidence

At Exact 3 `79621c62`, schedule a local iOS notification for a specific destination. Tap the banner with the app suspended. A native notification delegate receives the response and the route opens. Repeat after terminating the app and confirming the process exited. The same banner opens only the initial screen. In apple/swift/App.swift the scene's connection code reads user activities and URL contexts. It never forwards the notification response to an app-owned module.

A second run targeted SpringBoard directly. A control tap on empty space left the process stopped. A tap on the banner launched the app to the initial route with the notification delegate installed at native-view creation. Registering the delegate during `application(_:willFinishLaunchingWithOptions:)`, queuing a pending tap until the session is ready, and explicitly completing the response on the main thread opened the correct destination. No scene replacement was necessary. With the async delegate implementation, iOS 27.2 had raised an exception requiring main-thread completion during launch.

## What would help

Offer a startup callback for notification responses. Queue the payload until the module and session are ready and deliver it once. Cover both a cold start and a suspended process in the Apple integration suite.

## Local verification

On the local Exact 3 branch, a native view with the delivery grant can call
`context.takeLocalNotificationLaunch()`. The first call returned the local
identifier, the second returned nil. Removing the early app delegate
workaround still let the destination open in a new process and in a suspended
one. Both tests checked a blank Home Screen tap first.

Saving Settings before termination exposed a second failure. The scene
restored its old navigation stack over the reminder destination. An explicit
local tap now takes priority over restoration on the branch. When the app
is suspended, its active view replaces the detail route. The same test
from Settings opened the requested chat in each case. One Back action
reached the inbox. Ordinary launches still restore the saved chat.
