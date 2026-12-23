#!/usr/bin/env bash
# Usage and secrets: docs/releasing-macos.md
set -euo pipefail

usage() {
  echo "usage: $0 cert <out.p12> <name> <days> | create <keychain> | delete <keychain>" >&2
  exit 2
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

make_cert() {
  local out=$1 name=$2 days=$3
  : "${P12_PASSWORD:?P12_PASSWORD is required}"
  cat >"$tmp/req.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $name
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
  # The system LibreSSL writes a PKCS#12 that `security import` can read; OpenSSL 3 does not by default.
  (umask 077 && /usr/bin/openssl req -x509 -newkey rsa:3072 -nodes -days "$days" \
    -config "$tmp/req.cnf" -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null)
  (umask 077 && P12_PASSWORD="$P12_PASSWORD" /usr/bin/openssl pkcs12 -export -name "$name" \
    -inkey "$tmp/key.pem" -in "$tmp/cert.pem" -out "$out" -passout env:P12_PASSWORD)
}

# Imports MACOS_CERT_P12_BASE64 or a throwaway certificate, and prints the identity hash.
create_keychain() {
  local keychain=$1 password p12_password
  password=$(/usr/bin/openssl rand -hex 24)
  if [[ -n "${MACOS_CERT_P12_BASE64:-}" ]]; then
    p12_password=${MACOS_CERT_PASSWORD:?MACOS_CERT_PASSWORD is required}
    (umask 077 && base64 --decode <<<"$MACOS_CERT_P12_BASE64" >"$tmp/cert.p12")
  else
    p12_password=$(/usr/bin/openssl rand -hex 24)
    P12_PASSWORD=$p12_password make_cert "$tmp/cert.p12" "Queravue throwaway" 2
  fi
  security create-keychain -p "$password" "$keychain"
  security set-keychain-settings -lut 3600 "$keychain"
  security unlock-keychain -p "$password" "$keychain"
  security import "$tmp/cert.p12" -k "$keychain" -P "$p12_password" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null
  # codesign only finds identities in keychains on the search list; delete-keychain removes it again.
  local existing=()
  while IFS= read -r line; do
    line=${line#*\"}
    existing+=("${line%\"*}")
  done < <(security list-keychains -d user)
  security list-keychains -d user -s "$keychain" "${existing[@]}"
  security find-identity -p codesigning "$keychain" | awk '$2 ~ /^[0-9A-F]{40}$/ {print $2; exit}'
}

case "${1:-}" in
  cert) [[ $# -eq 4 ]] || usage; make_cert "$2" "$3" "$4" ;;
  create) [[ $# -eq 2 ]] || usage; create_keychain "$2" ;;
  delete) [[ $# -eq 2 ]] || usage; security delete-keychain "$2" ;;
  *) usage ;;
esac
