#!/bin/bash
# open the experiment on a named simulator. never select another booted phone by accident.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
bundle="$root/research/mux3/Mux.app"
if [[ "${1:-}" == --build ]]; then
  "$root/scripts/build-mux3.sh" simulator
  shift
fi
if [[ ! -d "$bundle" ]]; then "$root/scripts/build-mux3.sh" simulator; fi
if [[ "$#" -gt 1 ]]; then echo "usage: scripts/run-mux3.sh [--build] [simulator-udid]" >&2; exit 2; fi
udid="$(bun -e '
  const inventory = Bun.spawnSync(["xcrun", "simctl", "list", "devices", "available", "-j"])
  if (inventory.exitCode) throw Error("could not list iOS simulators")
  const phones = Object.entries(JSON.parse(inventory.stdout.toString()).devices)
    .filter(([runtime]) => runtime.includes(".iOS-")).flatMap(([, devices]) => devices)
  const requested = process.argv[1]
  const matched = phones.filter(phone => requested ? phone.udid === requested : phone.name === "Mux Exact 3 Parity")
  if (requested && matched.length !== 1) throw Error("pass the UDID of an available iOS simulator")
  if (matched.length > 1) throw Error("multiple parity simulators exist. specify one UDID")
  if (matched.length) console.log(matched[0].udid)
' "${1:-}")"
if [[ -z "$udid" ]]; then
  udid="$(xcrun simctl create 'Mux Exact 3 Parity' com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro)"
fi
identifier="$(plutil -extract CFBundleIdentifier raw "$bundle/Info.plist")"
[[ "$identifier" == org.exact.skeleton.mux3-core.development ]] || { echo "unexpected simulator app identifier" >&2; exit 1; }
xcrun simctl bootstatus "$udid" -b
xcrun simctl install "$udid" "$bundle"
xcrun simctl launch --terminate-running-process "$udid" "$identifier"
if ! open -b com.apple.iphonesimulator --args -CurrentDeviceUDID "$udid" 2>/dev/null; then
  echo "Simulator.app is unavailable. The headless simulator is running." >&2
fi
xcrun simctl spawn "$udid" launchctl list | grep -F "$identifier" >/dev/null
echo "Mux 3 is running on $udid"
