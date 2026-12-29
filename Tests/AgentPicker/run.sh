#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
mkdir -p build/agent-picker
xcrun swiftc -O Sources/AgentIntegrations.swift Sources/AgentPicker.swift Tests/AgentPicker/main.swift -o build/agent-picker/test
build/agent-picker/test
