#!/bin/bash
# Packs a finished app for a release. Usage: scripts/package.sh arm64|x86_64
set -euo pipefail # Stop at the first problem.
cd "$(dirname "$0")/.." # Work from the project's folder.
arch="${1:?Say arm64 or x86_64}" # The processor.
case "$arch" in arm64) label=Apple-Silicon ;; x86_64) label=Intel ;; *) exit 1 ;; esac # A name that people know.
mkdir -p dist # Where releases go.
file="dist/Mariner-$(cat VERSION)-$label.zip" # The release file.
ditto -c -k --keepParent "build/$arch/Mariner.app" "$file" # Keeps permissions and signatures.
(cd dist && shasum -a 256 "$(basename "$file")" > "$(basename "$file").sha256") # Lets people check the download.
echo "Packed $file ($(du -h "$file" | cut -f1))." # Done.
