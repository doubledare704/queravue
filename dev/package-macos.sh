#!/usr/bin/env bash
# Signs a built Queravue.app in place and puts it in an unsigned DMG (ADR 0044).
set -euo pipefail

if [[ $# -lt 4 || $# -gt 5 ]]; then
  echo "usage: $0 <Queravue.app> <identity> <keychain> <version> [out-dir]" >&2
  exit 2
fi
app=${1%/}
identity=$2
keychain=$3
version=$4
out_dir=${5:-dist}
entitlements="$(cd "$(dirname "$0")/.." && pwd)/app/macos/Runner/Release.entitlements"
core="$app/Contents/MacOS/queravued"

[[ -x "$core" ]] || { echo "error: $core is missing" >&2; exit 1; }

sign() {
  codesign --force --options runtime --timestamp=none --keychain "$keychain" --sign "$identity" "$@"
}

# codesign does not descend into Sparkle's helpers, so they are signed before the framework.
sparkle="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
for item in XPCServices/Installer.xpc XPCServices/Downloader.xpc Autoupdate Updater.app; do
  [[ -e "$sparkle/$item" ]] || { echo "error: $sparkle/$item is missing" >&2; exit 1; }
  sign --preserve-metadata=entitlements "$sparkle/$item"
done
for item in "$app"/Contents/Frameworks/*; do
  sign "$item"
done
sign --identifier dev.queravue.queravued "$core"
sign --entitlements "$entitlements" "$app"

codesign --verify --deep --strict --verbose=2 "$app"
for signed in "$app" "$core"; do
  granted=$(codesign --display --entitlements - --xml "$signed" 2>/dev/null)
  if grep -q get-task-allow <<<"$granted"; then
    echo "error: $signed still has get-task-allow" >&2
    exit 1
  fi
done

arch=universal
for binary in "$app/Contents/MacOS/Queravue" "$core"; do
  archs=" $(lipo -archs "$binary") "
  [[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || arch=$(uname -m)
done
[[ "$arch" != x86_64 ]] || arch=x64

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/$(basename "$app")"
ln -s /Applications "$stage/Applications"
mkdir -p "$out_dir"
dmg="$out_dir/Queravue-$version-macos-$arch.dmg"
# The DMG stays unsigned: Gatekeeper refuses to open a self-signed one.
hdiutil create -volname Queravue -srcfolder "$stage" -format ULFO -ov "$dmg" >/dev/null
echo "$dmg"
