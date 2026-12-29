#!/bin/bash
# Gera dist/KofeTeleprompter-<versão>.dmg, universal (Apple Silicon e Intel).
set -e
cd "$(dirname "$0")"
TMP=$(mktemp -d)
trap 'hdiutil detach -quiet "$TMP/mnt" 2>/dev/null || true; rm -rf "$TMP"' EXIT
mkdir "$TMP/stage" "$TMP/mnt"
APP="$TMP/stage/KofeTeleprompter.app"
ARCHS="arm64 x86_64" ./build.sh "$APP"
VERSION=$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")
ln -s /Applications "$TMP/stage/Applications"
cp AppIcon.icns "$TMP/stage/.VolumeIcon.icns"
hdiutil create -quiet -volname "KofeTeleprompter" -srcfolder "$TMP/stage" -format UDRW "$TMP/rw.dmg"
# Marca o volume como tendo ícone próprio.
hdiutil attach -quiet -nobrowse -mountpoint "$TMP/mnt" "$TMP/rw.dmg"
xattr -wx com.apple.FinderInfo 0000000000000000040000000000000000000000000000000000000000000000 "$TMP/mnt"
hdiutil detach -quiet "$TMP/mnt"
mkdir -p dist
DMG="dist/KofeTeleprompter-$VERSION.dmg"
hdiutil convert -quiet -ov "$TMP/rw.dmg" -format UDZO -o "$DMG"
(cd dist && shasum -a 256 "$(basename "$DMG")")
