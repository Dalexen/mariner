#!/bin/bash
# Builds Mariner.app for one kind of processor. Usage: scripts/build-app.sh arm64|x86_64
set -euo pipefail # Stop at the first problem.
cd "$(dirname "$0")/.." # Work from the project's folder.
arch="${1:?Say arm64 or x86_64}" # The processor to build for.
[[ "$arch" == arm64 || "$arch" == x86_64 ]] || { echo "Unknown processor: $arch" >&2; exit 1; } # Nothing else exists.
version="$(cat VERSION)" # One file holds the version.
project_url="${MARINER_PROJECT_URL:-https://github.com/}" # Where Help leads.
gecko="$PWD/build/gecko/Firefox.app/Contents" # From fetch-gecko.sh.
output="build/$arch" # The folder for this processor.
[ -d "$gecko" ] || { echo "Run scripts/fetch-gecko.sh first." >&2; exit 1; } # Cannot go on without the engine.
[ -f build/Mariner.icns ] || { echo "Run scripts/make-icon.sh first." >&2; exit 1; } # Cannot go on without the icon.

# 1. Compile the Swift program.
export GECKO_LIB_DIR="$gecko/MacOS" # Package.swift reads this.
swift build --configuration release --arch "$arch" --scratch-path "build/swift-$arch" --product Mariner # Each processor has a folder of its own.
program="$(swift build --configuration release --arch "$arch" --scratch-path "build/swift-$arch" --show-bin-path)/Mariner" # Where it ended up.

# 2. Start with an empty app, and move the last build aside instead of mixing with it.
mkdir -p "$output" # Make the folder.
[ ! -d "$output/Mariner.app" ] || mv "$output/Mariner.app" "$(mktemp -d)/" # macOS empties that place by itself.
contents="$output/Mariner.app/Contents" # Everything goes in here.
mkdir -p "$contents/MacOS" "$contents/Resources" "$contents/Frameworks" # The usual three folders.

# 3. Take from Firefox only what the engine needs. Its interface, artwork and updater stay behind.
for item in XUL crashhelper plugin-container.app gpu-helper.app media-plugin-helper.app; do # The engine and its helper programs.
  cp -R "$gecko/MacOS/$item" "$contents/MacOS/" # One at a time.
done
cp "$gecko/MacOS/"*.dylib "$contents/MacOS/" # The libraries that the engine loads.
cp -R "$gecko/Frameworks/ChannelPrefs.framework" "$contents/Frameworks/" # The engine is linked to this one.
for item in omni.ja platform.ini dependentlibs.list gmp-clearkey res; do # The engine's scripts, pages and pictures.
  cp -R "$gecko/Resources/$item" "$contents/Resources/" # One at a time.
done

# 4. Keep only the code for this processor.
find "$contents" -type f -print0 | while IFS= read -r -d '' file; do # Look at every file.
  if lipo -archs "$file" 2>/dev/null | grep -q ' '; then # Only programs and libraries for several processors.
    mode="$(stat -f %Lp "$file")" # Remember the permissions.
    lipo -thin "$arch" "$file" -output "$file.thin" # Take this processor's part.
    chmod "$mode" "$file.thin" # Give it the same permissions.
    mv -f "$file.thin" "$file" # Put it in place.
  fi
done

# 5. Add Mariner itself.
cp "$program" "$contents/MacOS/Mariner" # The Swift program.
strip -S "$contents/MacOS/Mariner" # Without the debug notes, which name folders on the builder's Mac.
cp -R App "$contents/Resources/navigator" # The part that runs inside Gecko.
sed -i '' "s/^Version=.*/Version=$version/; s/^BuildID=.*/BuildID=$(date -u +%Y%m%d%H%M%S)/" "$contents/Resources/navigator/application.ini" # A new BuildID clears old caches.
cp build/Mariner.icns LICENSE NOTICE.md "$contents/Resources/" # The icon and the licenses.
printf 'APPL????' > "$contents/PkgInfo" # An old custom that some tools still check.
sed "s|@VERSION@|$version|g; s|@PROJECT_URL@|$project_url|g" scripts/Info.plist > "$contents/Info.plist" # Fill in the blanks.
plutil -lint -s "$contents/Info.plist" # Refuse a broken file.

# 6. Give the helper programs their own names, because they are no longer Mozilla's builds.
for helper in "$contents/MacOS/"*.app; do # Each helper is a small app.
  plist="$helper/Contents/Info.plist" # Its description.
  /usr/libexec/PlistBuddy -c "Delete :CFBundleName" "$plist" 2>/dev/null || true # It may have no name.
  /usr/libexec/PlistBuddy -c "Add :CFBundleName string Mariner Helper" "$plist" # Its new name.
  find "$helper" -name InfoPlist.strings -print0 | while IFS= read -r -d '' strings; do # Translations would bring the old name back.
    printf 'CFBundleName = "Mariner Helper";\n' > "$strings" # So they get the new one too.
  done
done

# 7. Sign from the inside out. A dash means: no Apple certificate, only a seal.
codesign --force --sign - "$contents/MacOS/"*.dylib "$contents/MacOS/XUL" "$contents/MacOS/crashhelper" "$contents/Resources/gmp-clearkey/0.1/libclearkey.dylib" # The libraries.
codesign --force --sign - "$contents/Frameworks/ChannelPrefs.framework" "$contents/MacOS/"*.app # The bundles.
codesign --force --sign - "$output/Mariner.app" # The app itself comes last.
codesign --verify --deep --strict "$output/Mariner.app" # Refuse a broken seal.
echo "Built $output/Mariner.app ($(du -sh "$output/Mariner.app" | cut -f1))." # Done.
