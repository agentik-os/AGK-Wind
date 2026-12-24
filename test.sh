#!/bin/zsh
# Checks the app without showing a window or touching the fans.
set -euo pipefail
cd "${0:A:h}"; mkdir -p build
swiftc -swift-version 5 Sources/Shared/*.swift Sources/App/AppDelegate.swift Sources/App/Shortcut.swift Tests/main.swift -o build/wind-test
build/wind-test
