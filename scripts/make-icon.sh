#!/bin/bash
# Draws the app icon in every size that macOS wants.
set -euo pipefail # Stop at the first problem.
cd "$(dirname "$0")/.." # Work from the project's folder.
iconset="build/Mariner.iconset" # The folder that iconutil reads.
mkdir -p "$iconset" # Make it.
xcrun swiftc -target "$(uname -m)-apple-macosx14.0" -o build/make-icon scripts/icon/main.swift Sources/Mariner/Throbber.swift Sources/Mariner/Theme.swift # Reuse the throbber's drawing.
for points in 16 32 128 256 512; do # The sizes in points.
  build/make-icon "$points" "$iconset/icon_${points}x${points}.png" # For ordinary displays.
  build/make-icon "$((points * 2))" "$iconset/icon_${points}x${points}@2x.png" # For Retina displays.
done
iconutil --convert icns --output build/Mariner.icns "$iconset" # Pack them into one file.
brand="App/chrome/branding/content" # The pictures that Gecko's own pages ask for.
mkdir -p "$brand" # Make the folder.
for pixels in 16 32 48 64 128; do # The sizes they use.
  build/make-icon "$pixels" "$brand/icon$pixels.png" # One file for each.
done
build/make-icon 192 "$brand/about-logo.png" # The picture on "about:" pages.
build/make-icon 384 "$brand/about-logo@2x.png" # The same for Retina displays.
