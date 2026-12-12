# A custom navigation bar loses the back swipe in the iOS host

**Status:** Open
**Systems:** Apple host
**Severity:** P2
**Author:** Codex, from an external app
**Date:** 2026-12-12

## Evidence

Exact 3 at `79621c62`. Run a stack on iOS with navigationBack set to back, navigationBar set to none and a native view containing a scroll view. Push the next entry. An explicit back action returned to the first screen. A leading-edge drag left the second screen visible. A local leading-edge pan recognizer that sends the same back action restored navigation. This does not establish which recognizer took the original input.

## What would help

Cover a hidden bar and native scrolling child in a back gesture test. Include a cancelled swipe, a completed swipe and another push after returning.
