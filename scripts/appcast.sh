#!/bin/sh
# Generate a signed, single-version Sparkle feed without publishing anything.
set -eu
cd "$(dirname "$0")/.."
SDK=$(scripts/sparkle.sh)
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
DIR=$(mktemp -d)
trap 'rm -rf "$DIR"' EXIT
cp "dist/Sesle-$VERSION.dmg" "$DIR/"
"$SDK/bin/generate_appcast" --account dev.sesle.mac --maximum-deltas 0 \
    --download-url-prefix "https://github.com/${SESLE_REPO:?set SESLE_REPO=owner/name}/releases/download/v$VERSION/" "$DIR"
xcrun swift scripts/VerifyUpdate.swift "$DIR/appcast.xml"
mv "$DIR/appcast.xml" dist/appcast.xml
