#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
mkdir -p build
dir=$(mktemp -d "$PWD/build/models-test.XXXXXX")
trap 'rm -rf "$dir"' EXIT
say -o "$dir/test.aiff" 'Hello, this is a test of tiny A S R dictation.'
ffmpeg -v error -i "$dir/test.aiff" -ar 16000 -ac 1 -f f32le "$dir/test.f32le"
xcrun swiftc -swift-version 5 -target arm64-apple-macosx15.0 Sources/Log.swift Sources/SpeechModel.swift Tests/Models/main.swift -o "$dir/test"
"$dir/test" "$dir/test.f32le"
build/TinyDictate.app/Contents/MacOS/TinyDictate --selftest "$dir/test.f32le" --lang en
