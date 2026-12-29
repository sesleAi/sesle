#!/bin/sh
# Exercise Sparkle without using the production feed, signing key or app preferences.
set -eu
cd "$(dirname "$0")/../.."
root=$PWD
sdk=$(scripts/sparkle.sh)
dir=$(mktemp -d "$root/build/update-test.XXXXXX")
cleanup() {
    if [ -n "${server:-}" ]; then kill "$server" 2>/dev/null || true; fi
    if [ -n "${fixture:-}" ]; then kill "$fixture" 2>/dev/null || true; fi
    cd "$root"
    rm -rf "$dir"
}
trap cleanup EXIT
cd "$dir"
mkdir feed stage
xcrun swift "$root/Tests/Update/Fixture.swift" &
fixture=$!
app=Probe.app
ditto "$root/build/TinyDictate.app" "$app"
xcrun clang -fobjc-arc -F"$sdk" -framework AppKit -framework Sparkle -rpath @executable_path/../Frameworks "$root/Tests/Update/Probe.m" -o "$app/Contents/MacOS/TinyDictate"
info="$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "org.example.TinyDictateTest.$(uuidgen)" "$info"
plutil -replace SUFeedURL -string http://127.0.0.1:48372/appcast.xml "$info"
while [ ! -f public ]; do kill -0 "$fixture"; sleep .1; done
plutil -replace SUPublicEDKey -string "$(cat public)" "$info"
identity=$(security find-identity -v -p codesigning | awk -F'"' '/"Apple Development: / {print $2; exit}')
for version in 1 2; do
    plutil -replace CFBundleVersion -string "$version" "$info"
    plutil -replace CFBundleShortVersionString -string "$version" "$info"
    codesign -fs "${identity:--}" "$app"
    if [ "$version" = 1 ]; then ditto "$app" old.app; fi
done
mv "$app" stage/
mv old.app "$app"
hdiutil create -srcfolder stage -format UDZO feed/update.dmg
touch ready
wait "$fixture"
fixture=
python3 -m http.server 48372 --bind 127.0.0.1 --directory feed &
server=$!
sleep 1
kill -0 "$server"
"$app/Contents/MacOS/TinyDictate"
for i in $(seq 1 100); do
    if [ -f relaunched ]; then
        codesign --verify --deep --strict "$app"
        echo "Sparkle replaced and relaunched the test app with its preference intact"
        exit 0
    fi
    sleep .2
done
exit 1
