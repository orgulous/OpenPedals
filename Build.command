#!/bin/bash
set -eu
cd "$(dirname "$0")"
if ! xcode-select -p >/dev/null 2>&1; then
  echo "Install Apple's Command Line Tools, then run this script again."
  xcode-select --install
  exit 1
fi
export MACOSX_DEPLOYMENT_TARGET=13.0
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
app="$tmp/OpenPedals.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp -R Presets "$app/Contents/Resources/"
echo "Checking effects…"
xcrun clang++ -std=c++17 -O2 ChainTest.cpp -o "$tmp/check-chain"
"$tmp/check-chain"
echo "Building OpenPedals…"
xcrun clang++ -arch arm64 -std=c++17 -O2 -c Audio.cpp -o "$tmp/audio.o"
xcrun swiftc -module-cache-path "${TMPDIR:-/tmp}/openpedals-swift-modules-$UID" -swift-version 5 -target arm64-apple-macosx13.0 -parse-as-library -O -import-objc-header Bridge.h Chain.swift OpenPedals.swift "$tmp/audio.o" -lc++ -framework CoreAudio -framework CoreFoundation -framework AVFoundation -framework SwiftUI -o "$app/Contents/MacOS/OpenPedals"
codesign --force --sign - "$app"
mkdir -p build
dest="build/OpenPedals.app"
if [ -e "$dest" ]; then mv "$dest" "build/OpenPedals-$(date +%s).app"; fi
ditto "$app" "$dest"
echo "Built $PWD/$dest"
if [[ ${1:-} != --no-open ]]; then open "$dest"; fi
