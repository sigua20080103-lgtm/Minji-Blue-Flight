#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
app="outputs/Minji.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp work/Info.plist "$app/Contents/Info.plist"
cp work/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
# Compiled scripts may save their state into the signed bundle. Ship source.
cp work/Listen.applescript "$app/Contents/Resources/Listen.applescript"
zsh work/compile.sh -O -whole-module-optimization -file-prefix-map "$PWD=." -file-compilation-dir . work/Flight.swift work/Music.swift work/Import.swift work/Login.swift work/Motion.swift work/Play.swift -o "$app/Contents/MacOS/BlueFlight"
plutil -lint "$app/Contents/Info.plist"
codesign --force -s - --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"
