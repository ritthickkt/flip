#!/bin/zsh
# Builds Mira and installs it to ~/Applications.
set -e
cd "${0:A:h}"
APP=~/Applications/Mira.app
mkdir -p "$APP/Contents/MacOS"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.mira</string>
<key>CFBundleName</key><string>Mira</string>
<key>CFBundleExecutable</key><string>Mira</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 main.swift -o "$APP/Contents/MacOS/Mira"
codesign --force --sign - "$APP"
echo "Installed $APP"
