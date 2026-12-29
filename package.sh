#!/bin/sh
# Package the app. Release signing is separate so contributors need no private key.
set -eu
cd "$(dirname "$0")"
./build.sh
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
OUT="dist/TinyDictate-$VERSION.dmg"
mkdir -p dist
if [ ! -x build/dmg-env/bin/dmgbuild ]; then
    python3 -m venv build/dmg-env
    build/dmg-env/bin/pip install dmgbuild==1.6.5
fi
xcrun swift scripts/Background.swift
build/dmg-env/bin/dmgbuild -s scripts/dmg.py "Tiny Dictate" "$OUT"
hdiutil verify "$OUT" >/dev/null
echo "Packaged $OUT"
