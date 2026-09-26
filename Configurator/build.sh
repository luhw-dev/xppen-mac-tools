#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
APP="$HOME/Applications/Controle XP-Pen.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target arm64-apple-macosx13.0 Configurator/main.swift Configurator/App.swift Configurator/Store.swift \
  Configurator/DDCProtocol.swift Configurator/DDCService.swift \
  Configurator/DisplayStore.swift Configurator/DisplayView.swift \
  Configurator/OTDDocument.swift Configurator/OTDClient.swift \
  Configurator/OTDStore.swift Configurator/OTDViews.swift \
  Configurator/PressureCurve.swift Configurator/PenPage.swift Configurator/PenProfiles.swift \
  Configurator/PenArtwork.swift \
  Sources/ack05d/Config.swift Sources/ack05d/KeyStroke.swift -o "$APP/Contents/MacOS/ACK05Configurator"
cp app/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Pen photos are XPPen's and not in the repository; the app draws a placeholder
# for any that are missing (see assets/pens/README.md).
mkdir -p "$APP/Contents/Resources/pens"
for photo in assets/pens/*.png; do [ -e "$photo" ] && cp "$photo" "$APP/Contents/Resources/pens/"; done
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
