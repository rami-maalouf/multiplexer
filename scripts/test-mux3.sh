#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../apps/mux3"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
bun ../../scripts/exact3/sample.ts "$work/SampleInbox.json"
xcrun swiftc -parse-as-library modules/apple/{ChatModels,ClipboardPhoto,ComposerPaste,GIFCanvas,ReminderPlan,OfflineStore,ServerFeatures}.swift tests/Models.swift -o "$work/check"
"$work/check"
