#!/bin/bash
# open the experiment on a named simulator. never select another booted phone by accident.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
bundle="$root/research/mux3/Mux.app"
build=false
headless=false
usage() { echo "usage: scripts/run-mux3.sh [--build] [--headless] [simulator-udid]" >&2; }
while [[ "${1:-}" == --* ]]; do
  case "$1" in
    --build) build=true ;;
    --headless) headless=true ;;
    --help) usage; exit 0 ;;
    *) usage; exit 2 ;;
  esac
  shift
done
if [[ "$#" -gt 1 ]]; then usage; exit 2; fi
sim=(xcrun simctl)
if [[ -n "${MUX3_SIMULATOR_SET:-}" ]]; then
  [[ -d "$MUX3_SIMULATOR_SET" ]] || { echo "simulator set directory must exist" >&2; exit 2; }
  sim+=(--set "$MUX3_SIMULATOR_SET")
  headless=true
fi
udid="$(bun -e '
  const set = process.env.MUX3_SIMULATOR_SET
  const inventory = Bun.spawnSync(["xcrun", "simctl", ...(set ? ["--set", set] : []), "list", "devices", "available", "-j"])
  if (inventory.exitCode) throw Error("could not list iOS simulators")
  const phones = Object.entries(JSON.parse(inventory.stdout.toString()).devices)
    .filter(([runtime]) => runtime.includes(".iOS-")).flatMap(([, devices]) => devices)
  const requested = process.argv[1]
  const matched = phones.filter(phone => requested ? phone.udid === requested : phone.name === "Mux Exact 3 Parity")
  if (requested && matched.length !== 1) throw Error("pass the UDID of an available iOS simulator")
  if (matched.length > 1) throw Error("multiple parity simulators exist. specify one UDID")
  if (matched.length) console.log(matched[0].udid)
' "${1:-}")"
if [[ "$build" == true || ! -d "$bundle" ]]; then "$root/scripts/build-mux3.sh" simulator; fi
identifier="$(plutil -extract CFBundleIdentifier raw "$bundle/Info.plist")"
[[ "$identifier" == org.exact.skeleton.mux3-core.development ]] || { echo "unexpected simulator app identifier" >&2; exit 1; }
if [[ -z "$udid" ]]; then
  udid="$("${sim[@]}" create 'Mux Exact 3 Parity' com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro)"
fi
"${sim[@]}" bootstatus "$udid" -b
"${sim[@]}" install "$udid" "$bundle"
"${sim[@]}" launch --terminate-running-process "$udid" "$identifier"
if [[ "$headless" == false ]]; then
  # device hub uses a per-device url, including when its main window is already open.
  if ! open -b com.apple.dt.Devices "devices://device/open?id=$udid" 2>/dev/null &&
     ! open -b com.apple.iphonesimulator --args -CurrentDeviceUDID "$udid" 2>/dev/null; then
    echo "Couldn’t open Device Hub or Simulator. The simulator is running headlessly." >&2
  fi
fi
"${sim[@]}" spawn "$udid" launchctl list | grep -F "$identifier" >/dev/null
echo "Mux 3 is running on $udid"
