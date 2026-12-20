#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

root=$(cd "$(dirname "$0")/.." && pwd -P)
source "$root/scripts/deployment-target.sh"
out="$root/.build"
archive=screen-reader-lab-hosted-runtime-darwin-arm64.zip
name='Screen Reader Lab Setup.app'
identifier=com.accesslint.screenreaderlab.setup-proof
release=false
package=screen-reader-lab-setup-test-arm64.zip
build=${BUILD_NUMBER:-1}
version=${MARKETING_VERSION:-0.1.0}
feed=${SPARKLE_FEED_URL:-}
key=${SPARKLE_PUBLIC_KEY:-}

if [[ ${1:-} == --release ]]; then
  shift
  release=true
  name='Screen Reader Lab.app'
  identifier=com.accesslint.screenreaderlab.mac
  feed=https://github.com/AccessLint/screen-reader-lab-mac/releases/latest/download/appcast.xml
  : "${BUILD_NUMBER:?Set the release build number}"
  : "${MARKETING_VERSION:?Set the release version}"
fi
input=${1:-"$out/runtime"}

if [[ ! "$build" =~ ^[1-9][0-9]{0,14}$ || ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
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

if [[ "$release" = true ]]; then
  checksum=$(plutil -extract sha256 raw -expect string -o - "$root/runtime.lock.json")
  [[ "$(cat "$input/$archive.sha256")" == "$checksum  $archive" ]] || {
    echo 'Runtime checksum does not match runtime.lock.json.' >&2
    exit 1
  }
fi

mkdir -p "$out"
staging=$(mktemp -d "$out/hosted-setup.XXXXXXXX")
trap 'rm -rf "$staging"' EXIT
app="$staging/$name"
contents="$app/Contents"
runtime="$contents/Resources/Runtime"
mkdir -p "$contents/MacOS" "$runtime"
cp "$root/Resources/PrivacyInfo.xcprivacy" "$contents/Resources/PrivacyInfo.xcprivacy"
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
[[ "$(plutil -extract supportsWorkerSync raw -expect bool -o - "$runtime/release.json")" = true ]] || {
  echo "Use a hosted runtime that supports automatic worker updates." >&2
  exit 1
}
[[ "$(plutil -extract supportsPairingRenewal raw -expect bool -o - "$runtime/release.json")" = true ]] || {
  echo "Use a hosted runtime that supports pairing a disconnected Mac again." >&2
  exit 1
}
[[ "$(plutil -extract base raw -expect string -o - "$runtime/release.json")" = ghcr.io/cirruslabs/macos-tahoe-base@sha256:* ]] || {
  echo "Use a hosted runtime with the macOS Tahoe base image." >&2
  exit 1
}
[[ -x "$runtime/scripts/screen-reader-lab" && -f "$runtime/host/hosted.sh" ]] || {
  echo "Missing Screen Reader Lab CLI in the hosted runtime." >&2
  exit 1
}

observers=("$runtime"/guest/native/darwin-arm64/*.app)
observer=${observers[0]}
observer_plist="$observer/Contents/Info.plist"
if [[ ${#observers[@]} != 1 || ! -f "$observer_plist" || "$(plutil -extract CFBundleIdentifier raw -expect string -o - "$observer_plist")" != com.accesslint.voiceover.observer ]]; then
  echo 'Expected one Screen Reader Lab observer in the hosted runtime.' >&2
  exit 1
fi
observer_name=$(plutil -extract CFBundleName raw -expect string -o - "$observer_plist")
observer_executable=$(plutil -extract CFBundleExecutable raw -expect string -o - "$observer_plist")
verify_deployment_target "$observer/Contents/MacOS/$observer_executable"

if [[ "$release" = true ]]; then
  revision=$(plutil -extract revision raw -expect string -o - "$root/runtime.lock.json")
  [[ "$(plutil -extract development raw -expect bool -o - "$runtime/release.json")" = false &&
     "$(plutil -extract modified raw -expect bool -o - "$runtime/release.json")" = false &&
     "$(plutil -extract screenreaders raw -expect string -o - "$runtime/release.json")" = "$revision" ]] || {
    echo 'Expected a clean release build of the pinned runtime.' >&2
    exit 1
  }
  xcrun stapler validate "$observer"
  for binary in "$observer" "$runtime/runtime/tart.app" "$runtime/runtime/bun" "$runtime/guest/bin/cloudflared"; do
    codesign --verify --deep --strict "$binary"
  done
  (cd "$runtime" && shasum -a 256 -c payload.sha256)
fi

"$root/scripts/prepare-sparkle.sh" "$staging/sparkle"
mkdir -p "$contents/Frameworks"
ditto "$staging/sparkle/Sparkle.framework" "$contents/Frameworks/Sparkle.framework"
cp "$staging/sparkle/LICENSE" "$contents/Resources/Sparkle-LICENSE.txt"
cp "$root/LICENSE" "$contents/Resources/LICENSE.txt"
xcrun swiftc -target "$host_target" -parse-as-library -swift-version 6 -F "$contents/Frameworks" -framework Sparkle \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  "$root"/Sources/*.swift -o "$contents/MacOS/HostedSetup"
plist="$contents/Info.plist"
xcrun actool "$root/Resources/AppIcon.icon" --app-icon AppIcon \
  --platform macosx --target-device mac --minimum-deployment-target "$minimum_macos" \
  --compile "$contents/Resources" --output-partial-info-plist "$plist" \
  --output-format human-readable-text --warnings --notices
verify_deployment_target "$contents/MacOS/HostedSetup"
plutil -insert LSMinimumSystemVersion -string "$minimum_macos" "$plist"
plutil -insert CFBundleExecutable -string HostedSetup "$plist"
plutil -insert CFBundleIdentifier -string "$identifier" "$plist"
plutil -insert CFBundleName -string "${name%.app}" "$plist"
plutil -insert ObserverName -string "$observer_name" "$plist"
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
if [[ "$release" = true ]]; then
  if [[ -e "$out/$name" ]]; then mv "$out/$name" "$staging/previous.app"; fi
  mv "$app" "$out/"
  if [[ -e "$out/release-tools" ]]; then mv "$out/release-tools" "$staging/previous-tools"; fi
  mv "$staging/sparkle/bin" "$out/release-tools"
  echo "Prepared $out/$name for Developer ID signing."
  exit 0
fi
codesign --sign - "$app"
codesign --verify --strict --deep "$app"
ditto -c -k --keepParent "$app" "$staging/$package"
(cd "$staging" && shasum -a 256 "$package" > "$package.sha256")

if [[ -e "$out/$name" ]]; then mv "$out/$name" "$staging/previous.app"; fi
mv "$app" "$staging/$package" "$staging/$package.sha256" "$out/"
printf 'Built %s\nPackaged %s\n' "$out/$name" "$out/$package"
