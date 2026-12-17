#!/bin/bash
# build the isolated iphone port with stock exact and the same matrix libraries as mux.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
output="$root/research/mux3"
variant="${2:-preview}"
case "$variant" in
  original|offline)
    if [[ "$variant" == offline && "${1:-simulator}" != simulator ]]; then
      echo "the offline fixture requires an iPhone simulator" >&2
      exit 2
    fi
    app="$root/apps/multiplexer"
    output="$output/$variant"
    ;;
  preview) app="$root/apps/mux3" ;;
  *) echo "usage: scripts/build-mux3.sh [simulator|device] [preview|original] or simulator offline" >&2; exit 2 ;;
esac
export EXACT_ROOT="${EXACT_ROOT:-${EXACT3:-$root/../exact/current}}"
if [[ ! -d "$EXACT_ROOT" ]]; then echo "set EXACT_ROOT to the current Exact checkout. see docs/exact3.md." >&2; exit 2; fi
EXACT_ROOT="$(cd "$EXACT_ROOT" && pwd -P)"
bin="$EXACT_ROOT/target/debug"
for tool in contract exact exact-apple-tool; do
  if [[ ! -x "$bin/$tool" ]]; then echo "missing $bin/$tool. follow docs/exact3.md to build the tools." >&2; exit 2; fi
done
sdk="$root/apps/multiplexer/modules/apple"
minimum="$(plutil -extract host.ios.minimumOS raw "$app/app.json")"
platform="${1:-simulator}"
case "$platform" in
  simulator)
    family=iphonesimulator
    suffix=-simulator
    bundle="$output/Mux.app"
    ;;
  device)
    family=iphoneos
    suffix=""
    bundle="$output/device/Mux.app"
    ;;
  *) echo "usage: scripts/build-mux3.sh [simulator|device] [preview|original]" >&2; exit 2 ;;
esac
target="arm64-apple-ios$minimum$suffix"
ffi="$sdk/MatrixSDKFFI.xcframework/ios-arm64$suffix"
work="$output/$platform"
export CARGO_PROFILE_DEV_DEBUG="${CARGO_PROFILE_DEV_DEBUG:-0}" CARGO_INCREMENTAL="${CARGO_INCREMENTAL:-0}"
if [[ ! -f "$ffi/libmatrix_sdk_ffi.a" ]] || ! compgen -G "$sdk/sdk-*.swift" >/dev/null; then
  "$root/scripts/setup-matrix-sdk.sh"
fi
mkdir -p "$work"
stage="$(mktemp -d "$work/staging.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
# only app sources and this target's frameworks belong in the host input.
if [[ "$variant" != preview ]]; then
  src="$stage/mux-original"
  result=0
  bun "$root/scripts/exact3/original.ts" "$EXACT_ROOT" "$src" || result=$?
  for report in contract-ios.json host-ios.json; do
    if [[ -f "$src/$report" ]]; then mv "$src/$report" "$work/$report"; fi
  done
  if [[ "$result" != 0 ]]; then echo "see reports in $work" >&2; exit "$result"; fi
  apple="$src/modules/matrix/ios"
  if [[ "$variant" == offline ]]; then
    bun "$root/scripts/exact3/offline/stage.ts" "$apple"
  fi
else
  src="$stage/mux3"
  apple="$src/modules/apple"
  mkdir -p "$apple"
  cp "$app"/{app.json,app.contract} "$src/"
  cp "$app"/modules/apple/*.swift "$sdk/PhotoScrollView.swift" "$apple/"
  { printf 'import MatrixCore\n'; cat "$sdk/PhoneContacts.swift"; } > "$apple/PhoneContacts.swift"
  (cd "$src"; "$bin/contract" build app.contract --target ios --json --errors-only)
fi
frameworks="$apple/Frameworks/$family"
mkdir -p "$frameworks"
cd "$src"
"$bin/exact" build ios --plan --sdk "$platform" --json > "$work/plan.json" || { cat "$work/plan.json" >&2; exit 1; }
sdkpath="$(xcrun --sdk "$family" --show-sdk-path)"
inputs="$( { xcrun swiftc --version 2>&1; echo "$sdkpath $target"; shasum -a 256 "$root/scripts/build-mux3.sh" "$ffi"/Headers/MatrixSDKFFI/*; } | shasum -a 256 )"
compile_library() {
  local name="$1"
  shift
  local hash framework="$frameworks/$name.framework"
  hash="$( { echo "$inputs"; shasum -a 256 "$@"; } | shasum -a 256 )"
  inputs="$hash"
  if [[ ! -f "$work/lib$name.a" || ! -f "$work/$name.swiftmodule" || ! -f "$work/$name.hash" || "$(cat "$work/$name.hash")" != "$hash" ]]; then
    xcrun --sdk "$family" swiftc -parse-as-library -swift-version 5 -whole-module-optimization \
      -sdk "$sdkpath" -target "$target" -I "$ffi/Headers" -I "$work" \
      -module-name "$name" -emit-module -emit-module-path "$work/$name.swiftmodule" \
      -emit-library -static -o "$work/lib$name.a" "$@"
    echo "$hash" > "$work/$name.hash"
  fi
  mkdir -p "$framework/Modules/$name.swiftmodule"
  cp "$work/lib$name.a" "$framework/$name"
  cp "$work/$name.swiftmodule" "$framework/Modules/$name.swiftmodule/arm64-apple-ios$suffix.swiftmodule"
}
compile_library MatrixRustSDK "$sdk"/sdk-*.swift
compile_library MatrixCore "$root"/matrix-core/Sources/MatrixCore/*.swift

# exact discovers static frameworks in the selected sdk directory. keep the vendor files intact.
bridge="$frameworks/MatrixSDKFFI.framework"
mkdir -p "$bridge/Modules" "$bridge/Headers"
cp "$ffi"/Headers/MatrixSDKFFI/*.h "$bridge/Headers/"
cp "$ffi/libmatrix_sdk_ffi.a" "$bridge/MatrixSDKFFI"
sed -e 's/^module MatrixSDKFFI {/framework module MatrixSDKFFI {/' -e '/^export /i\
link "c++"\
link "z"\
link "sqlite3"\
link framework "Security"\
link framework "SystemConfiguration"
' "$ffi/Headers/MatrixSDKFFI/module.modulemap" > "$bridge/Modules/module.modulemap"
cd "$EXACT_ROOT"
"$bin/exact-apple-tool" build "$platform" --app "$src/app.contract" development core > "$work/build.json" || { cat "$work/build.json" >&2; exit 1; }
source_app="$(plutil -extract result.bundle raw "$work/build.json")"
cp -R "$source_app" "$stage/Mux.app"
cd "$stage/Mux.app"
assets="$root/apps/multiplexer/assets"
if [[ "$variant" != preview ]]; then
  cp "$src/PrivacyInfo.xcprivacy" .
  networks="assets/networks"
else
  networks="."
  bun "$root/scripts/exact3/sample.ts" SampleInbox.json
  bun -e '
    const { emojiGroups } = await import(process.argv[1])
    const groups = emojiGroups.map(([id, name, list]) => ({
      id, name,
      entries: list.trim().split("\n").map(row => {
        const [id, name, words = ""] = row.split("\t")
        if (!id || !name) throw Error("invalid reaction data")
        return { id, name, keywords: (name + " " + words).toLowerCase() }
      })
    }))
    await Bun.write("Reactions.json", JSON.stringify(groups))
  ' "$root/apps/multiplexer/emoji.ts"
  sips -z 320 320 "$assets/mux-icon.png" --out MuxMark.png >/dev/null
fi
mkdir -p "$networks"
for file in "$assets"/networks/*.svg; do
  name="$(basename "$file" .svg)"
  if [[ "$name" == discord ]]; then
    # coresvg needs spaces between the compact arc flags in this asset.
    sed -E 's/ 0 0([01])([.-])/ 0 0 \1 \2/g' "$file" > "$stage/discord.svg"
    file="$stage/discord.svg"
  fi
  sips -s format png -z 90 90 "$file" --out "$networks/$name.png" >/dev/null
done
for size in 120 180; do
  sips -z "$size" "$size" "$assets/mux-icon.png" --out "Mux$size.png" >/dev/null
done
bun "$root/scripts/exact3/package.ts" "$src/app.json" "$platform"
if [[ "$variant" == offline ]]; then
  plutil -replace CFBundleIdentifier -string org.exact.skeleton.mux-offline.development Info.plist
  plutil -replace CFBundleDisplayName -string "Mux Offline" Info.plist
  plutil -remove CFBundleURLTypes Info.plist
fi
if [[ "$platform" == simulator ]]; then
  codesign --force --sign - --preserve-metadata=entitlements . >&2
  codesign --verify --strict .
fi
cd "$root"
if [[ -d "$bundle" ]]; then mv "$bundle" "$stage/previous.app"; fi
mv "$stage/Mux.app" "$bundle"
echo "$bundle"
