#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

root=$(cd "$(dirname "$0")/.." && pwd -P)
out="$root/.build"
input=${1:-"$out/runtime"}
archive=screen-reader-lab-hosted-runtime-darwin-arm64.zip
name='Screen Reader Lab Setup.app'
package=screen-reader-lab-setup-test-arm64.zip
build=${BUILD_NUMBER:-1}
version=${MARKETING_VERSION:-0.1.0}
feed=${SPARKLE_FEED_URL:-}
key=${SPARKLE_PUBLIC_KEY:-}

if [[ ! "$build" =~ ^[1-9][0-9]*$ || ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Use a positive integer for BUILD_NUMBER and a MARKETING_VERSION like 0.1.0." >&2
  exit 2
fi
if [[ -n "$feed" || -n "$key" ]]; then
  if [[ ! "$feed" =~ ^https://[a-zA-Z0-9.-]+(:[0-9]+)?/[^[:space:]]+$ || ! "$key" =~ ^[A-Za-z0-9+/]{43}=$ ]]; then
    echo "Provide an HTTPS SPARKLE_FEED_URL and the base64 Ed25519 SPARKLE_PUBLIC_KEY together." >&2
    exit 2
  fi
  package="screen-reader-lab-setup-test-$build-arm64.zip"
fi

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
[[ "$(plutil -extract supportsPairing raw -expect bool -o - "$runtime/release.json")" = true ]] || {
  echo "Use a hosted runtime that supports in-app pairing." >&2
  exit 1
}
[[ -x "$runtime/scripts/screen-reader-lab" && -f "$runtime/host/hosted.sh" ]] || {
  echo "Missing Screen Reader Lab CLI in the hosted runtime." >&2
  exit 1
}

"$root/scripts/prepare-sparkle.sh" "$staging/sparkle"
mkdir -p "$contents/Frameworks"
ditto "$staging/sparkle/Sparkle.framework" "$contents/Frameworks/Sparkle.framework"
cp "$staging/sparkle/LICENSE" "$contents/Resources/Sparkle-LICENSE.txt"
cp "$root/LICENSE" "$contents/Resources/LICENSE.txt"
xcrun swiftc -parse-as-library -swift-version 6 -F "$contents/Frameworks" -framework Sparkle \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  "$root/Sources/HostedSetup.swift" -o "$contents/MacOS/HostedSetup"
plist="$contents/Info.plist"
plutil -create xml1 "$plist"
plutil -insert CFBundleExecutable -string HostedSetup "$plist"
plutil -insert CFBundleIdentifier -string com.accesslint.screenreaderlab.setup-proof "$plist"
plutil -insert CFBundleName -string 'Screen Reader Lab Setup' "$plist"
plutil -insert CFBundlePackageType -string APPL "$plist"
plutil -insert CFBundleVersion -string "$build" "$plist"
plutil -insert CFBundleShortVersionString -string "$version" "$plist"
if [[ -n "$feed" ]]; then
  plutil -insert SUFeedURL -string "$feed" "$plist"
  plutil -insert SUPublicEDKey -string "$key" "$plist"
  plutil -insert SUEnableAutomaticChecks -bool NO "$plist"
  plutil -insert SUAllowsAutomaticUpdates -bool NO "$plist"
  plutil -insert SUVerifyUpdateBeforeExtraction -bool YES "$plist"
  plutil -insert SURequireSignedFeed -bool YES "$plist"
  plutil -insert SURequireFeedBundleIdentifier -bool YES "$plist"
fi
codesign --sign - "$app"
codesign --verify --strict --deep "$app"
ditto -c -k --keepParent "$app" "$staging/$package"
(cd "$staging" && shasum -a 256 "$package" > "$package.sha256")

if [[ -e "$out/$name" ]]; then mv "$out/$name" "$staging/previous.app"; fi
mv "$app" "$staging/$package" "$staging/$package.sha256" "$out/"
printf 'Built %s\nPackaged %s\n' "$out/$name" "$out/$package"
