#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

root=$(cd "$(dirname "$0")/.." && pwd -P)
out="$root/.build"
input=${1:-"$out/runtime"}
archive=screen-reader-lab-hosted-runtime-darwin-arm64.zip
name='Screen Reader Lab Setup.app'
package=screen-reader-lab-setup-test-arm64.zip

if [[ $# -gt 1 || ! -f "$input/$archive" || ! -f "$input/$archive.sha256" ]]; then
  echo "Provide $archive and its .sha256 in .build/runtime or pass the directory containing both files." >&2
  exit 2
fi

mkdir -p "$out"
staging=$(mktemp -d "$out/hosted-setup.XXXXXXXX")
trap 'rm -rf "$staging"' EXIT
app="$staging/$name"
contents="$app/Contents"
runtime="$contents/Resources/Runtime"
mkdir -p "$contents/MacOS" "$runtime"
(
  cd "$input"
  [[ "$(shasum -a 256 "$archive")" = "$(cat "$archive.sha256")" ]] || {
    echo "Hosted runtime checksum mismatch." >&2
    exit 1
  }
  unzip -q "$archive" -d "$runtime"
)
[[ "$(plutil -extract interfaceVersion raw -expect integer -o - "$runtime/release.json")" = 1 ]] || {
  echo "Expected hosted runtime interface version 1." >&2
  exit 1
}
[[ -x "$runtime/scripts/voiceover-hosted" ]] || {
  echo "Missing hosted runtime launcher." >&2
  exit 1
}

xcrun swiftc -parse-as-library -swift-version 6 "$root/Sources/HostedSetup.swift" -o "$contents/MacOS/HostedSetup"
plist="$contents/Info.plist"
plutil -create xml1 "$plist"
plutil -insert CFBundleExecutable -string HostedSetup "$plist"
plutil -insert CFBundleIdentifier -string com.accesslint.screenreaderlab.setup-proof "$plist"
plutil -insert CFBundleName -string 'Screen Reader Lab Setup' "$plist"
plutil -insert CFBundlePackageType -string APPL "$plist"
plutil -insert CFBundleVersion -string 1 "$plist"
codesign --sign - "$app"
codesign --verify --strict --deep "$app"
ditto -c -k --keepParent "$app" "$staging/$package"
(cd "$staging" && shasum -a 256 "$package" > "$package.sha256")

if [[ -e "$out/$name" ]]; then mv "$out/$name" "$staging/previous.app"; fi
mv "$app" "$staging/$package" "$staging/$package.sha256" "$out/"
printf 'Built %s\nPackaged %s\n' "$out/$name" "$out/$package"
