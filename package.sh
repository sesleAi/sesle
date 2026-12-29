#!/bin/sh
# Build TinyDictate.app and package it as a drag-to-Applications DMG in dist/.
set -eu

ROOT="$(cd "$(dirname "$0")" && pwd)"
"$ROOT/build.sh"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist")"
APP="$ROOT/build/TinyDictate.app"
OUT="$ROOT/dist/TinyDictate-$VERSION.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

mkdir -p "$ROOT/dist"
cp -R "$APP" "$STAGE/TinyDictate.app"
cp -R "$ROOT/LICENSES" "$STAGE/Licenses"
cp "$ROOT/LICENSE" "$ROOT/THIRD_PARTY_NOTICES.md" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

hdiutil create -volname "TinyDictate" -srcfolder "$STAGE" -ov -format UDZO "$OUT" >/dev/null
echo "Packaged $OUT"
