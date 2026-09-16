#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
GESTURES_APP="$HOME/Applications/Gestos XP-Pen.app"
mkdir -p "$GESTURES_APP/Contents/MacOS"
swiftc -O -target arm64-apple-macosx13.0 TouchGestures/App.swift TouchGestures/Gesture.swift TouchGestures/TouchMouseFilter.swift Sources/ack05d/KeyStroke.swift -o "$GESTURES_APP/Contents/MacOS/TouchGestures"
cat > "$GESTURES_APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Gestos XP-Pen</string>
<key>CFBundleIdentifier</key><string>local.xppen.touchgestures</string>
<key>CFBundleExecutable</key><string>TouchGestures</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$GESTURES_APP"
