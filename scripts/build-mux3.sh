#!/bin/bash
# build an isolated arm64 app without changing either framework or signing for distribution.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
app="$root/apps/mux3"
exact3="${EXACT3:-$root/../exact3-ios}"
if [[ ! -d "$exact3" ]]; then echo "set EXACT3 to the pinned Exact 3 checkout" >&2; exit 2; fi
EXACT_ROOT="$(cd "$exact3" && pwd -P)"
export EXACT_ROOT
bin="$EXACT_ROOT/target/debug"
for tool in contract exact exact-apple-tool; do
  if [[ ! -x "$bin/$tool" ]]; then echo "missing $bin/$tool. follow docs/exact3.md to build the tools." >&2; exit 2; fi
done
sdk="$root/apps/multiplexer/modules/apple"
minimum="$(plutil -extract host.ios.minimumOS raw "$app/app.json")"
build_number="$(plutil -extract host.ios.buildNumber raw "$app/app.json")"
platform="${1:-simulator}"
case "$platform" in
  simulator)
    export MUX3_SDK=iphonesimulator MUX3_TARGET="arm64-apple-ios$minimum-simulator"
    slice=ios-arm64-simulator
    bundle="$root/research/mux3/Mux.app"
    ;;
  device)
    export MUX3_SDK=iphoneos MUX3_TARGET="arm64-apple-ios$minimum"
    slice=ios-arm64
    bundle="$root/research/mux3/device/Mux.app"
    ;;
  *) echo "usage: scripts/build-mux3.sh [simulator|device]" >&2; exit 2 ;;
esac
export MUX3_FFI="$sdk/MatrixSDKFFI.xcframework/$slice"
export MUX3_PHOTO_VIEW="$sdk/PhotoScrollView.swift"
export MUX3_MODULE="$app/modules/apple/MuxModule.swift"
export MUX3_LIB="$root/research/mux3/$platform"
export CARGO_PROFILE_DEV_DEBUG="${CARGO_PROFILE_DEV_DEBUG:-0}" CARGO_INCREMENTAL="${CARGO_INCREMENTAL:-0}"
if [[ ! -f "$MUX3_FFI/libmatrix_sdk_ffi.a" ]]; then "$root/scripts/setup-matrix-sdk.sh"; fi
mkdir -p "$MUX3_LIB"
# the shipping host compiles these types together. the experiment uses a module boundary.
{ printf 'import MatrixCore\n'; cat "$sdk/PhoneContacts.swift"; } > "$MUX3_LIB/PhoneContacts.swift"
cd "$app"
"$bin/contract" build app.contract --target ios --json --errors-only
"$bin/exact" build ios --plan --sdk "$platform" --json > "$MUX3_LIB/plan.json"
sdkpath="$(/usr/bin/xcrun --sdk "$MUX3_SDK" --show-sdk-path)"
inputs="$( { /usr/bin/xcrun swiftc --version 2>&1; echo "$sdkpath $MUX3_TARGET"; shasum -a 256 "$root/scripts/build-mux3.sh" "$MUX3_FFI"/Headers/MatrixSDKFFI/*; } | shasum -a 256 )"
compile_library() {
  local name="$1"
  shift
  local hash
  hash="$( { echo "$inputs"; shasum -a 256 "$@"; } | shasum -a 256 )"
  inputs="$hash"
  if [[ -f "$MUX3_LIB/lib$name.a" && -f "$MUX3_LIB/$name.swiftmodule" && -f "$MUX3_LIB/$name.hash" && "$(cat "$MUX3_LIB/$name.hash")" == "$hash" ]]; then return; fi
  /usr/bin/xcrun --sdk "$MUX3_SDK" swiftc -parse-as-library -swift-version 5 -whole-module-optimization \
    -sdk "$sdkpath" -target "$MUX3_TARGET" -I "$MUX3_FFI/Headers" -I "$MUX3_LIB" \
    -module-name "$name" -emit-module -emit-module-path "$MUX3_LIB/$name.swiftmodule" \
    -emit-library -static -o "$MUX3_LIB/lib$name.a" "$@"
  echo "$hash" > "$MUX3_LIB/$name.hash"
}
compile_library MatrixRustSDK "$sdk"/sdk-*.swift
compile_library MatrixCore "$root"/matrix-core/Sources/MatrixCore/*.swift
cd "$EXACT_ROOT"
PATH="$root/scripts/exact3:$PATH" "$bin/exact-apple-tool" build "$platform" --app "$app/app.contract" development core > "$MUX3_LIB/build.json" || { cat "$MUX3_LIB/build.json" >&2; exit 1; }
source_app="$(plutil -extract result.bundle raw "$MUX3_LIB/build.json")"
stage="$(mktemp -d "$MUX3_LIB/staging.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
cp -R "$source_app" "$stage/Mux.app"
cd "$stage/Mux.app"
assets="$root/apps/multiplexer/assets"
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
for file in "$assets"/networks/*.svg; do
  name="$(basename "$file" .svg)"
  if [[ "$name" == discord ]]; then
    # coresvg needs spaces between the compact arc flags in this asset.
    sed -E 's/ 0 0([01])([.-])/ 0 0 \1 \2/g' "$file" > "$stage/discord.svg"
    file="$stage/discord.svg"
  fi
  sips -s format png -z 72 72 "$file" --out "$name.png" >/dev/null
done
for size in 120 180; do
  sips -z "$size" "$size" "$assets/mux-icon.png" --out "Mux$size.png" >/dev/null
done
plutil -convert json -o - Info.plist | bun -e '
  const { host: { ios }, apple: { permissions } } = await Bun.file(process.argv[1]).json()
  const built = await Bun.stdin.json()
  const expected = {
    MinimumOSVersion: ios.minimumOS,
    UIStatusBarHidden: ios.statusBarHidden,
    UIDeviceFamily: ios.deviceFamily.map(name => ({ iphone: 1, ipad: 2 })[name]),
    ...permissions,
  }
  for (const [key, value] of Object.entries(expected)) {
    if (JSON.stringify(built[key]) !== JSON.stringify(value))
      throw Error("The Exact 3 host did not apply " + key + " from app.json")
  }
' "$app/app.json"
plutil -replace CFBundleURLTypes -json '[{"CFBundleURLSchemes":["mux3-experiment"]}]' Info.plist
sips -z 320 320 "$assets/mux-icon.png" --out MuxMark.png >/dev/null
plutil -replace CFBundleName -string Mux Info.plist
plutil -replace CFBundleDisplayName -string "Mux 3" Info.plist
plutil -replace CFBundleVersion -string "$build_number" Info.plist
plutil -replace CFBundleIconFiles -json '["Mux120.png","Mux180.png"]' Info.plist
if [[ "$platform" == simulator ]]; then
  codesign --force --sign - --preserve-metadata=entitlements . >&2
  codesign --verify --strict .
else
  plutil -replace CFBundleIdentifier -string com.ramimaalouf.multiplexer.exact3 Info.plist
fi
cd "$root"
if [[ -d "$bundle" ]]; then mv "$bundle" "$stage/previous.app"; fi
mv "$stage/Mux.app" "$bundle"
echo "$bundle"
