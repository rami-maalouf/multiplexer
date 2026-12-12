#!/bin/bash
# link the same pinned sdk into the ios app and the disposable recovery test device.
set -euo pipefail
lib="$1"
ffi="$2"
shift 2
exec /usr/bin/xcrun "$@" -I "$lib" -I "$ffi/Headers" \
  "$lib/libMatrixCore.a" "$lib/libMatrixRustSDK.a" "$ffi/libmatrix_sdk_ffi.a" \
  -framework Security -framework SystemConfiguration -lsqlite3 -lz -lc++
