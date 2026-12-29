#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
xcrun swiftc -swift-version 5 Sources/AgentIntegrations.swift Sources/PromptHook.swift Sources/TerminalEdit.swift Sources/TextComparison.swift Sources/CaretSpacing.swift Sources/Vocabulary.swift Sources/Language.swift Sources/VoiceCommands.swift Sources/Continuation.swift Sources/ModelPacks.swift Tests/main.swift -o build/vocabulary-tests
build/vocabulary-tests "$@"
