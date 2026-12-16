#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

root=$(cd "$(dirname "$0")/.." && pwd -P)
manifest="$root/scripts/dependencies.json"
version=$(plutil -extract sparkle.version raw -expect string -o - "$manifest")
checksum=$(plutil -extract sparkle.archiveSha256 raw -expect string -o - "$manifest")
name="Sparkle-$version.tar.xz"
archive="$root/.build/$name"
candidate=$archive
destination=${1:-"$root/.build/sparkle"}

mkdir -p "$root/.build"
if [[ ! -f "$archive" ]]; then
  candidate=$(mktemp "$archive.XXXXXXXX")
  trap 'rm -f "$candidate"' EXIT
  curl --fail --silent --show-error --location --retry 3 --proto '=https' \
    "https://github.com/sparkle-project/Sparkle/releases/download/$version/$name" -o "$candidate"
fi
[[ "$(shasum -a 256 "$candidate")" = "$checksum  $candidate" ]] || {
  echo "Sparkle checksum mismatch. Remove $archive and retry." >&2
  exit 1
}
if [[ "$candidate" != "$archive" ]]; then mv "$candidate" "$archive"; fi
mkdir -p "$destination"
tar -xf "$archive" -C "$destination" ./Sparkle.framework ./LICENSE ./bin
