# Identify source checks omitted from a successful macOS plan

**Status:** Open
**Systems:** CLI, macOS, build planning
**Severity:** P3
**Author:** Codex, from an app outside Exact
**Date:** 2026-12-17

Tested on upstream Exact `ed529cc29`.

On the same staged app, `exact build macos --plan --json` returned success with zero findings, `exact check macos --json` rejected the first import and `contract build app.contract --target macos --json --errors-only` reported all fourteen errors. The equivalent iOS plan rejected the first import.

State in the successful plan which checks have yet to run and name the command that checks the app sources.
