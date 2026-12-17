#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

: "${SPARKLE_PRIVATE_KEY:?Missing Sparkle EdDSA signing key}"
key=$SPARKLE_PRIVATE_KEY
unset SPARKLE_PRIVATE_KEY
source "$(dirname "$0")/deployment-target.sh"
cd "$(dirname "$0")/../.build"
bin="$PWD/release-tools"
cd release
archive="Screen-Reader-Lab-$MARKETING_VERSION.zip"
prefix="https://github.com/AccessLint/screen-reader-lab-mac/releases/download/v$MARKETING_VERSION/"
shasum -a 256 -c "$archive.sha256"
printf '%s\n' "$key" | "$bin/generate_appcast" --ed-key-file - --download-url-prefix "$prefix" -o appcast.xml .

read_feed() {
  xmllint --nonet --xpath "string(/rss/channel/$1)" appcast.xml
}

[[ "$(read_feed '*[local-name()="bundleIdentifier"]')" = com.accesslint.screenreaderlab.mac ]] || exit 1
[[ "$(read_feed 'item/*[local-name()="version"]')" = "$BUILD_NUMBER" ]] || exit 1
[[ "$(read_feed 'item/*[local-name()="minimumSystemVersion"]')" = "$minimum_macos" ]] || {
  echo "Sparkle must require macOS $minimum_macos." >&2
  exit 1
}
[[ "$(read_feed 'item/enclosure/@url')" = "$prefix$archive" ]] || exit 1
signature=$(read_feed 'item/enclosure/@*[local-name()="edSignature"]')
[[ -n "$signature" ]] || {
  echo "Missing archive signature. Check the Sparkle key pair." >&2
  exit 1
}
printf '%s\n' "$key" | "$bin/sign_update" --ed-key-file - --verify "$archive" "$signature"
printf '%s\n' "$key" | "$bin/sign_update" --ed-key-file - --verify appcast.xml
