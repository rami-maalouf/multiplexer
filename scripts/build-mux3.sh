#!/bin/bash
# build the isolated arm64 simulator experiment without changing either framework.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
app="$root/apps/mux3"
export EXACT_ROOT="$(cd "${EXACT3:?set EXACT3 to the Exact 3 checkout}" && pwd -P)"
bin="$EXACT_ROOT/target/debug"
sdk="$root/apps/multiplexer/modules/apple"
export MUX3_FFI="$sdk/MatrixSDKFFI.xcframework/ios-arm64-simulator"
export MUX3_PHOTO_VIEW="$sdk/PhotoScrollView.swift"
export MUX3_MODULE="$app/modules/apple/MuxModule.swift"
export MUX3_LIB="$root/research/mux3/simulator"
if [[ ! -f "$MUX3_FFI/libmatrix_sdk_ffi.a" ]]; then "$root/scripts/setup-matrix-sdk.sh"; fi
mkdir -p "$MUX3_LIB"
cd "$app"
"$bin/contract" build app.contract --target ios --json --errors-only
"$bin/exact" build ios --plan --sdk simulator --json > "$MUX3_LIB/plan.json"
sdkpath="$(/usr/bin/xcrun --sdk iphonesimulator --show-sdk-path)"
compile_library() {
  local name="$1"
  shift
  local hash
  hash="$( { /usr/bin/xcrun swiftc --version 2>&1; echo "$sdkpath"; shasum -a 256 "$@"; } | shasum -a 256 )"
  if [[ -f "$MUX3_LIB/lib$name.a" && -f "$MUX3_LIB/$name.swiftmodule" && -f "$MUX3_LIB/$name.hash" && "$(cat "$MUX3_LIB/$name.hash")" == "$hash" ]]; then return; fi
  /usr/bin/xcrun --sdk iphonesimulator swiftc -parse-as-library -swift-version 5 -whole-module-optimization \
    -sdk "$sdkpath" -target arm64-apple-ios17.0-simulator -I "$MUX3_FFI/Headers" -I "$MUX3_LIB" \
    -module-name "$name" -emit-module -emit-module-path "$MUX3_LIB/$name.swiftmodule" \
    -emit-library -static -o "$MUX3_LIB/lib$name.a" "$@"
  echo "$hash" > "$MUX3_LIB/$name.hash"
}
compile_library MatrixRustSDK "$sdk"/sdk-*.swift
compile_library MatrixCore "$root"/matrix-core/Sources/MatrixCore/*.swift
cd "$EXACT_ROOT"
PATH="$root/scripts/exact3:$PATH" "$bin/exact-apple-tool" build simulator --app "$app/app.contract" development core > "$MUX3_LIB/build.json" || { cat "$MUX3_LIB/build.json" >&2; exit 1; }
source_app="$(plutil -extract result.bundle raw "$MUX3_LIB/build.json")"
bundle="$root/research/mux3/Mux.app"
stage="$(mktemp -d "$MUX3_LIB/staging.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
cp -R "$source_app" "$stage/Mux.app"
cd "$stage/Mux.app"
assets="$root/apps/multiplexer/assets"
for file in "$assets"/networks/*.svg; do
  sips -s format png -z 72 72 "$file" --out "$(basename "$file" .svg).png" >/dev/null
done
for size in 120 180; do
  sips -z "$size" "$size" "$assets/mux-icon.png" --out "Mux$size.png" >/dev/null
done
plutil -replace UIStatusBarHidden -bool false Info.plist
sips -z 320 320 "$assets/mux-icon.png" --out MuxMark.png >/dev/null
plutil -replace CFBundleName -string Mux Info.plist
plutil -replace CFBundleDisplayName -string "Mux 3" Info.plist
plutil -replace CFBundleIconFiles -json '["Mux120.png","Mux180.png"]' Info.plist
plutil -replace MinimumOSVersion -string 17.0 Info.plist
plutil -replace NSMicrophoneUsageDescription -string "Record voice messages for your chats." Info.plist
plutil -replace NSCameraUsageDescription -string "Take a photo for a conversation." Info.plist
codesign --force --sign - --preserve-metadata=entitlements . >&2
codesign --verify --strict .
cd "$root"
if [[ -d "$bundle" ]]; then mv "$bundle" "$stage/previous.app"; fi
mv "$stage/Mux.app" "$bundle"
echo "$bundle"
