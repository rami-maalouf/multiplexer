#!/usr/bin/env bash
# writes the KLIPY app key from the mac's keychain into apps/multiplexer/.env.local (gitignored),
# where the build reads it (app.json's "env": KLIPY_KEY). the key is never printed.
# KLIPY_ACCOUNT=production picks the production key; the default is the test key (100 calls an hour).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
account="${KLIPY_ACCOUNT:-test}"
key="$(security find-generic-password -s multiplexer-klipy -a "$account" -w)"
if [[ ! "$key" =~ ^[^[:space:]]+$ ]]; then
  echo "the KLIPY Keychain item is empty or contains whitespace" >&2
  exit 1
fi
env_file="$root/apps/multiplexer/.env.local"
tmp="$(mktemp "$env_file.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
if [[ -f "$env_file" ]]; then
  awk '!/^[[:space:]]*(export[[:space:]]+)?KLIPY_KEY[[:space:]]*=/' "$env_file" > "$tmp"
fi
printf 'KLIPY_KEY=%s\n' "$key" >> "$tmp"
mv "$tmp" "$env_file"
echo "KLIPY_KEY ($account) written to apps/multiplexer/.env.local"
