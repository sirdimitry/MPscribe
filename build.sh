#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=build/MPScribe.app/Contents
mkdir -p "$app/MacOS" "$app/Resources"
cp Sources/transcribe.py "$app/Resources/"
cat > "$app/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MPScribe</string>
<key>CFBundleIdentifier</key><string>local.mpscribe.desktop</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleDevelopmentRegion</key><string>ru</string>
</dict></plist>
PLIST
xcrun swiftc -parse-as-library -target arm64-apple-macosx14.0 Sources/*.swift -o "$app/MacOS/MPScribe"
codesign --force --sign - build/MPScribe.app
