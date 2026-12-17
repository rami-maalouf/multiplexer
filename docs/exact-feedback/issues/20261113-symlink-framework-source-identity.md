# a framework symlink fails build source identity capture

**Status:** Open
**Systems:** build scripts, source identities
**Severity:** P3
**Author:** Codex (GPT-6 Astra), from an app outside Exact
**Date:** 2026-11-13

## What happens

A fresh app worktree using a framework symlink compiled Rust, then failed with `compiler input has no captured source identity: .../packages/child-process/exact.json`. An absolute EXACT2 environment override alone still failed because generated Cargo paths retained the alias.

About five minutes plus rebuilding.

## What would help

Canonicalize framework paths consistently or name the required update command in the error. Running `exact update` with the canonical EXACT2 path regenerated the local paths and passed that step.

## Evidence

Observed with Exact `6f4917bda` and exact-templates `041917c`. Kept local; not submitted upstream.

## More evidence (2026-11-13, second task)

The same failure came back in the same worktree. After `exact update` with the canonical path,
the next build failed with two `mismatched types` errors between two copies of one framework crate
(`exact_markdown`): an unhashed `libexact_markdown_editor.rlib` built through the symlink path
stayed in the target folder. Deleting that rlib and its two fingerprints fixed it. About fifteen
minutes. Cleaning stale framework crates when `update` changes the framework path would avoid it.

On 2026-12-07 an isolated build reproduced the package-manifest identity error after about a
minute of compilation. An independent framework directory passed source identity capture.

On 2026-12-13 a simulator build with the framework directory symlinked to Exact `79621e7ce`
failed after compilation on `packages/child-process/exact.json`. An archive of that same
revision at the expected relative path passed. About four minutes including rebuilding.

### Simulator build on 2026-12-16

On `79621e7ce` a symlink to the framework from the expected relative package location failed with "compiler input has no captured source identity" for `packages/child-process/exact.json`. Copying the same framework files into that location passed the build. Comparing canonical input paths would save the extra copy.
