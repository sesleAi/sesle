#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
sdk=$(scripts/sparkle.sh)
dir=$(mktemp -d "$PWD/build/setup-test.XXXXXX")
trap 'rm -rf "$dir"' EXIT
app=build/TinyDictate.app
host="$dir/Probe.app"
ditto "$app" "$host"
plutil -replace CFBundleIdentifier -string "org.example.TinyDictateSetup.$(uuidgen)" "$host/Contents/Info.plist"
xcrun swiftc -F"$sdk" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    Sources/Permissions.swift Sources/Setup.swift Tests/Setup/main.swift -o "$host/Contents/MacOS/TinyDictate"
codesign -fs - "$host"
say -o "$dir/test.aiff" 'Hello, this is a test of tiny A S R dictation.'
ffmpeg -v error -i "$dir/test.aiff" -ar 16000 -ac 1 -f f32le "$dir/test.f32le"
sample=$("$app/Contents/MacOS/TinyDictate" --selftest "$dir/test.f32le" --lang en)
test -n "$sample"
printf '%s' "$sample" > "$dir/sample"
"$host/Contents/MacOS/TinyDictate"
for i in $(seq 1 100); do
    if [ -f "$dir/passed" ]; then
        echo "Permission, restart, resume, practice field and late result tests passed"
        exit 0
    fi
    sleep .2
done
cat "$dir"/step-* 2>/dev/null || true
echo "Setup did not resume and finish after restart" >&2
exit 1
