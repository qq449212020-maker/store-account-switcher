#!/bin/sh
set -eu
cd "$(dirname "$0")"
app="build/商店换号助手.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/Store.icns "$app/Contents/Resources/"
xcrun swiftc Sources/main.swift -o "$app/Contents/MacOS/StoreHelper"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
