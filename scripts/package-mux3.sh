#!/bin/bash
# make local inspection bundles from the two builds, without signing or uploading.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
out="$root/research/mux3"
for bundle in "$out/Mux.app" "$out/device/Mux.app"; do
  [[ -f "$bundle/Info.plist" ]] || { echo "build simulator and device first" >&2; exit 2; }
done
codesign --verify --strict "$out/Mux.app"
if [[ "$(plutil -extract CFBundleIdentifier raw "$out/device/Mux.app/Info.plist")" != com.ramimaalouf.multiplexer.exact3 ]] ||
   codesign -d "$out/device/Mux.app" 2>/dev/null || [[ -e "$out/device/Mux.app/embedded.mobileprovision" ]]; then
  echo "expected an unsigned Mux 3 device app" >&2
  exit 1
fi
stage="$(mktemp -d "$out/package.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
kit="$stage/Mux 3 Simulator"
mkdir -p "$kit/research/mux3" "$kit/scripts"
ditto "$out/Mux.app" "$kit/research/mux3/Mux.app"
cp "$root/scripts/run-mux3.sh" "$kit/scripts/"
cat > "$kit/Launch Mux 3.command" <<'SH'
#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH="$HOME/.bun/bin:/opt/homebrew/bin:$PATH"
exec ./scripts/run-mux3.sh "$@"
SH
chmod +x "$kit/Launch Mux 3.command"
cat > "$kit/Read me.txt" <<'TXT'
Mux 3 for iPhone Simulator

On an Apple silicon Mac with Xcode, an iPhone 17 Pro simulator runtime and Bun,
open Launch Mux 3.command. Keep the folder together. The launcher uses the
simulator named Mux Exact 3 Parity. Choose Explore sample inbox for a local demo.

For live messaging use a designated Matrix test account and sign out afterward.
This experiment has separate storage. Production push is unavailable.
TXT
ditto -c -k --keepParent "$kit" "$stage/mux3-simulator.zip"
ditto -c -k --keepParent "$out/device/Mux.app" "$stage/mux3-iphone-unsigned.zip"
for file in mux3-simulator.zip mux3-iphone-unsigned.zip; do
  unzip -tq "$stage/$file" >/dev/null
  mv "$stage/$file" "$out/$file"
  echo "$out/$file"
done
