#!/bin/sh
# Builds day-light.app next to this script.
set -e
cd "$(dirname "$0")"
app=day-light.app/Contents
mkdir -p "$app/MacOS" "$app/Resources"
cp icon.icns "$app/Resources/"
swiftc -O -swift-version 5 -target arm64-apple-macosx26.0 main.swift glimmer.swift -o "$app/MacOS/day-light"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.day-light</string>
<key>CFBundleName</key><string>day-light</string>
<key>CFBundleExecutable</key><string>day-light</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - day-light.app
