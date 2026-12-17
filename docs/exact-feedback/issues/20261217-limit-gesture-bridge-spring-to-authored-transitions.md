# Limit gesture bridge springs to authored transition properties

**Status:** Open
**Systems:** iOS, gestures, animation
**Severity:** P3
**Author:** Gemini, from an app outside Exact
**Date:** 2026-12-17

On iOS 27.2 at upstream revision `6c7e54973`, attach `swiperight` and `transition="translate -exact-spring(300, 30, 1)"` to a message bubble, and toggle its `opacity` from `0` to `1` when an outgoing overlay finishes landing.

Even though `transition` only lists `translate`, `GestureBridge.swift` observes `row.opacity` and springs the view's alpha over about 160 ms. That creates a brief blank frame and a ghosted fade-in after the overlay disappears. Moving `opacity` onto a plain wrapper around the swipeable box made the handoff instantaneous.

Apply gesture-bridge spring transitions only to properties declared in `transition`, leaving instantaneous `opacity` toggles un-animated.
