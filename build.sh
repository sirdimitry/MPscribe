#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
stage=$(mktemp -d "$PWD/build/assembly.XXXXXX")
app="$stage/MPScribe.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
runtime="$HOME/Library/Application Support/MPScribe/runtime/bin/python"
uv pip install --no-deps --python "$runtime" --target "$stage/mlx" -r packaging/mlx-wheels.txt
"$runtime" packaging/runtime.py "$app/Resources/Runtime" "$stage/mlx"
mkdir "$stage/AppIcon.iconset"
xcrun swift packaging/Icon.swift "$stage/AppIcon.iconset"
iconutil -c icns "$stage/AppIcon.iconset" -o "$app/Resources/AppIcon.icns"
ffmpeg=$("$runtime" -c 'from imageio_ffmpeg import get_ffmpeg_exe; print(get_ffmpeg_exe())')
cp "$ffmpeg" "$app/MacOS/ffmpeg"
codesign --force --sign - "$app/MacOS/ffmpeg"
cp Sources/folders.py Sources/links.py Sources/compare.py Sources/speech.py Sources/models.py Sources/models.json Sources/transcribe.py "$app/Resources/"
if [[ "${MPSCRIBE_PRIVATE_ADOBE:-0}" == 1 && -f build/private-worker/adobe.py ]]; then
    cp build/private-worker/adobe.py "$app/Resources/"
fi
cat > "$app/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>CFBundleExecutable</key><string>MPScribe</string>
<key>CFBundleIdentifier</key><string>local.mpscribe.desktop</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.6.3</string>
<key>CFBundleVersion</key><string>10</string>
<key>CFBundleDevelopmentRegion</key><string>ru</string>
</dict></plist>
PLIST
xcrun swiftc -parse-as-library -target arm64-apple-macosx14.0 Sources/*.swift -o "$app/MacOS/MPScribe"
codesign --force --sign - "$stage/MPScribe.app"
codesign --verify --deep --strict "$stage/MPScribe.app"
if [[ -d build/MPScribe.app ]]; then
    mv build/MPScribe.app "$stage/previous.app"
fi
mv "$stage/MPScribe.app" build/MPScribe.app
