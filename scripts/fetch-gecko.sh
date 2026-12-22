#!/bin/bash
# Downloads the exact Firefox release that supplies Mariner's engine, and checks it.
set -euo pipefail # Stop at the first problem.
cd "$(dirname "$0")/.." # Work from the project's folder.
version="153.9.0esr" # GeckoRuntime.swift relies on this release line.
sha256="123e1a3c0da93281fb1e79d68102055861591c7ba05c1ee7322711aa16ef9b6e" # From Mozilla's SHA256SUMS file for this release.
target="build/gecko/Firefox.app" # Where the other scripts expect it.
if [ -d "$target" ]; then # It may be there already.
  echo "Gecko is already in $target." # Nothing to do.
  exit 0 # Done.
fi
mkdir -p build/gecko # Make the folder.
image="build/firefox-$version.dmg" # Where the download goes.
[ -f "$image" ] || curl --fail --location --output "$image" "https://download-installer.cdn.mozilla.net/pub/firefox/releases/$version/mac/en-US/Firefox%20$version.dmg" # Straight from Mozilla.
echo "$sha256  $image" | shasum -a 256 --check # Refuse anything but the expected file.
mount="$(mktemp -d)" # An empty folder to open the image in.
hdiutil attach -nobrowse -readonly -mountpoint "$mount" "$image" > /dev/null # Open it.
trap 'hdiutil detach "$mount" > /dev/null' EXIT # Close it again, whatever happens.
cp -R "$mount/Firefox.app" "$target" # Take the app out.
echo "Gecko $version is ready." # Done.
