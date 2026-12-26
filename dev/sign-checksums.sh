#!/usr/bin/env bash
# Writes and signs <dir>/SHA256SUMS. Needs MINISIGN_SECRET_KEY (the key file's text) and MINISIGN_PASSWORD.
set -euo pipefail
cd "$1"
: "${MINISIGN_SECRET_KEY:?}" "${MINISIGN_PASSWORD?}"
rm -f SHA256SUMS SHA256SUMS.minisig
sums="$(sha256sum -- *)"
printf '%s\n' "$sums" > SHA256SUMS
key="$(mktemp)"
trap 'rm -f "$key"' EXIT
printf '%s\n' "$MINISIGN_SECRET_KEY" > "$key"
printf '%s\n' "$MINISIGN_PASSWORD" | minisign -S -s "$key" -m SHA256SUMS
