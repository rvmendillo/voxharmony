#!/usr/bin/env bash
# Makes VoxHarmony.xcodeproj from project.yml with a fixed XcodeGen release (MIT licence).
# Homebrew has to compile XcodeGen on Intel Macs, which takes longer than the rest of the build.
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.49.1
sha256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
folder="${TMPDIR:-/tmp}/xcodegen-$version"
if [ ! -x "$folder/xcodegen/bin/xcodegen" ]; then
  mkdir -p "$folder"
  curl -fsSL --retry 3 -o "$folder/xcodegen.zip" "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip"
  echo "$sha256  $folder/xcodegen.zip" | shasum -a 256 -c -
  unzip -qo "$folder/xcodegen.zip" -d "$folder"
fi
scripts/fetch_sounds.sh
"$folder/xcodegen/bin/xcodegen" generate
