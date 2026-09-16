#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
APP="$HOME/Applications/Controle XP-Pen.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target arm64-apple-macosx13.0 Configurator/App.swift Configurator/Store.swift Sources/ack05d/Config.swift Sources/ack05d/KeyStroke.swift -o "$APP/Contents/MacOS/ACK05Configurator"
cp app/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Controle XP-Pen</string>
<key>CFBundleIdentifier</key><string>local.xppen.remote-configurator</string>
<key>CFBundleExecutable</key><string>ACK05Configurator</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
