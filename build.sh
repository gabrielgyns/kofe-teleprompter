#!/bin/bash
set -e
cd "$(dirname "$0")"
APP=${1:-KofeTeleprompter.app} # destino opcional, útil para testar sem mexer no app em uso
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp AppIcon.icns "$APP/Contents/Resources/"
# ARCHS="arm64 x86_64" gera um app universal (Apple Silicon e Intel)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
BINS=()
for A in ${ARCHS:-$(uname -m)}; do
  swiftc -O -target "$A-apple-macosx13.0" main.swift Matcher.swift Voice.swift -o "$TMP/$A"
  BINS+=("$TMP/$A")
done
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/KofeTeleprompter"
cat > "$APP"/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>KofeTeleprompter</string>
<key>CFBundleIdentifier</key><string>com.kofetech.teleprompter</string>
<key>CFBundleName</key><string>KofeTeleprompter</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.4</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSMicrophoneUsageDescription</key><string>Para o texto acompanhar a sua leitura. O áudio é processado no seu Mac e não é gravado.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>Para o texto acompanhar a sua leitura. O reconhecimento roda no seu Mac.</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force -s - "$APP"
