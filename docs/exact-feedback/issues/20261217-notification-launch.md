# Expose local notification responses on cold scene connection

**Status:** Open
**Systems:** Apple host, native modules, notifications
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `ed529cc29`.

A native application that passed the iOS plan failed at build time because its old `ExactModuleContext.takeLocalNotificationLaunch` helper was a local addition. Registering a notification center delegate in the module initializer handles responses delivered to that delegate. The stock scene delegate does not forward a response delivered only in `UIScene.ConnectionOptions`.

Offer a documented one-shot launch response to the module, including the action and origin. A normal launch still needs to work without any response.
