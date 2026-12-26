#!/usr/bin/env bash
# Usage: package-linux.sh <flutter bundle> <version> <out dir>; needs APPIMAGETOOL and APPIMAGE_RUNTIME.
set -euo pipefail
bundle="$1" version="$2" out="$3"
: "${APPIMAGETOOL:?}" "${APPIMAGE_RUNTIME:?}"
here="$(cd "$(dirname "$0")" && pwd)"
icons="$here/../app/macos/Runner/Assets.xcassets/AppIcon.appiconset"
id=dev.queravue.queravue
name="Queravue-$version-linux-x64"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$out"

add_desktop_files() {
  install -Dm644 "$here/linux/$id.desktop" "$1/usr/share/applications/$id.desktop"
  for size in 16 32 64 128 256 512; do
    install -Dm644 "$icons/app_icon_$size.png" "$1/usr/share/icons/hicolor/${size}x$size/apps/$id.png"
  done
}

appdir="$work/AppDir"
mkdir -p "$appdir/usr/bin"
cp -a "$bundle/." "$appdir/usr/bin/"
add_desktop_files "$appdir"
cp "$here/linux/$id.desktop" "$appdir/"
cp "$icons/app_icon_256.png" "$appdir/$id.png"
install -m755 "$here/linux/AppRun" "$appdir/AppRun"
ARCH=x86_64 "$APPIMAGETOOL" --appimage-extract-and-run --no-appstream \
  --runtime-file "$APPIMAGE_RUNTIME" "$appdir" "$out/$name.AppImage"

deb="$work/deb"
mkdir -p "$deb/opt/queravue" "$deb/usr/bin" "$deb/DEBIAN"
cp -a "$bundle/." "$deb/opt/queravue/"
ln -s /opt/queravue/queravue "$deb/usr/bin/queravue"
ln -s /opt/queravue/queravued "$deb/usr/bin/queravued"
add_desktop_files "$deb"
install -m755 "$here/linux/prerm" "$deb/DEBIAN/prerm"
cat > "$deb/DEBIAN/control" <<CONTROL
Package: queravue
Version: $(printf %s "$version" | sed 's/-/~/')
Architecture: amd64
Maintainer: doubledare704 <doubledare704@users.noreply.github.com>
Section: database
Priority: optional
Depends: libc6 (>= 2.35), libstdc++6, libgtk-3-0 | libgtk-3-0t64, liblzma5
Recommends: gnome-keyring
Homepage: https://github.com/doubledare704/queravue
Description: Database client for SQL and NoSQL
CONTROL
dpkg-deb --root-owner-group --build "$deb" "$out/$name.deb"
