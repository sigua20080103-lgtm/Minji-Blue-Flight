#!/bin/zsh
set -e
cd "$(dirname "$0")/.."
swiftc -swift-version 5 -target arm64-apple-macosx13.0 -module-cache-path work/swiftcache work/Art.swift "$@"
