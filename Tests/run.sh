#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
xcrun swiftc -swift-version 5 Sources/TextComparison.swift Sources/CaretSpacing.swift Sources/Vocabulary.swift Tests/main.swift -o build/vocabulary-tests
build/vocabulary-tests "$@"
