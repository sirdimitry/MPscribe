#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app="$PWD/build/MPScribe.app"
codesign --verify --strict --deep "$app"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
stage=$(mktemp -d "$PWD/build/dmg.XXXXXX")
mkdir "$stage/volume"
cp -cR "$app" "$stage/volume/"
ln -s /Applications "$stage/volume/Applications"
name="MPScribe-$version-arm64.dmg"
hdiutil create -quiet -volname MPScribe -srcfolder "$stage/volume" -format UDZO -fs HFS+ "$stage/$name"
hdiutil verify -quiet "$stage/$name"
mv "$stage/$name" "build/$name"
echo "build/$name"
