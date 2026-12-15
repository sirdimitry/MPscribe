#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=build/MPScribe.app/Contents
mkdir -p "$app/MacOS" "$app/Resources"
runtime="$HOME/Library/Application Support/MPScribe/runtime/bin/python"
ffmpeg=$("$runtime" -c 'from imageio_ffmpeg import get_ffmpeg_exe; print(get_ffmpeg_exe())')
cp "$ffmpeg" "$app/MacOS/ffmpeg"
codesign --force --sign - "$app/MacOS/ffmpeg"
cp Sources/folders.py Sources/links.py Sources/compare.py Sources/speech.py Sources/models.py Sources/models.json Sources/transcribe.py "$app/Resources/"
if [[ -f build/private-worker/adobe.py ]]; then
    cp build/private-worker/adobe.py "$app/Resources/"
fi
cat > "$app/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MPScribe</string>
<key>CFBundleIdentifier</key><string>local.mpscribe.desktop</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.5.0</string>
<key>CFBundleVersion</key><string>5</string>
<key>CFBundleDevelopmentRegion</key><string>ru</string>
</dict></plist>
PLIST
xcrun swiftc -parse-as-library -target arm64-apple-macosx14.0 Sources/*.swift -o "$app/MacOS/MPScribe"
codesign --force --sign - build/MPScribe.app
