#!/usr/bin/env bash
# Fetches the instrument sounds, GeneralUser GS 2.0.3 by S. Christian Collins, from their public source.
# They hold recorded samples, so they are not in this repository (constitution III). The checksum fixes the version.
set -euo pipefail
cd "$(dirname "$0")/.."
file=App/Sounds/GeneralUser-GS.sf2
sha256=9575028c7a1f589f5770fccc8cff2734566af40cd26ed836944e9a5152688cfe
commit=684543d5e5efaef08d02be50dcda8d552478fa60
sum() { if command -v sha256sum > /dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
if [ ! -f "$file" ] || [ "$(sum "$file")" != "$sha256" ]; then
  mkdir -p "$(dirname "$file")"
  curl -fsSL --retry 4 --retry-delay 3 -o "$file.new" "https://raw.githubusercontent.com/mrbumpy409/GeneralUser-GS/$commit/GeneralUser-GS.sf2"
  [ "$(sum "$file.new")" = "$sha256" ] || { echo "The instrument sounds are not the expected file."; rm -f "$file.new"; exit 1; }
  mv "$file.new" "$file"
fi
