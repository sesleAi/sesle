#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
version=2.11.1
dir="build/Sparkle-$version"
if [ ! -x "$dir/bin/generate_appcast" ]; then
    mkdir -p build
    tmp=$(mktemp -d build/sparkle.XXXXXX)
    trap 'rm -rf "$tmp"' EXIT
    curl --proto '=https' -fsSL "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" -o "$tmp/archive"
    echo "d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98  $tmp/archive" | shasum -a 256 -c - >&2
    mkdir "$tmp/sdk"
    tar xf "$tmp/archive" -C "$tmp/sdk"
    mv "$tmp/sdk" "$dir"
fi
echo "$PWD/$dir"
