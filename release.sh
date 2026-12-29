#!/bin/bash
# Gera dist/Teleprompter-<versão>.dmg, universal (Apple Silicon e Intel).
set -e
cd "$(dirname "$0")"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ARCHS="arm64 x86_64" ./build.sh "$STAGE/Teleprompter.app"
VERSION=$(plutil -extract CFBundleShortVersionString raw "$STAGE/Teleprompter.app/Contents/Info.plist")
ln -s /Applications "$STAGE/Applications"
mkdir -p dist
DMG="dist/Teleprompter-$VERSION.dmg"
hdiutil create -quiet -ov -volname "Teleprompter" -srcfolder "$STAGE" -format UDZO "$DMG"
(cd dist && shasum -a 256 "$(basename "$DMG")")
