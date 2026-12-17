#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

: "${VOICEOVER_CERTIFICATE_BASE64:?Missing Developer ID Application certificate}"
: "${VOICEOVER_CERTIFICATE_PASSWORD:?Missing certificate password}"
: "${VOICEOVER_NOTARY_KEY_BASE64:?Missing App Store Connect private key}"
: "${VOICEOVER_NOTARY_KEY_ID:?Missing notary key ID}"

cd "$(dirname "$0")/../.build"
app="$PWD/Screen Reader Lab.app"
plist="$app/Contents/Info.plist"
[[ "$(plutil -extract CFBundleIdentifier raw -o - "$plist")" = com.accesslint.screenreaderlab.mac ]] || exit 1
[[ "$(plutil -extract CFBundleShortVersionString raw -o - "$plist")" = "$MARKETING_VERSION" ]] || exit 1
[[ "$(plutil -extract CFBundleVersion raw -o - "$plist")" = "$BUILD_NUMBER" ]] || exit 1

work=$(mktemp -d "${RUNNER_TEMP:-$TMPDIR}/screen-reader-lab.XXXXXXXX")
keychain="$work/release.keychain-db"
cleanup() {
  security delete-keychain "$keychain" >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

printf '%s' "$VOICEOVER_CERTIFICATE_BASE64" | base64 -D > "$work/certificate.p12"
printf '%s' "$VOICEOVER_NOTARY_KEY_BASE64" | base64 -D > "$work/notary.p8"
unset VOICEOVER_CERTIFICATE_BASE64 VOICEOVER_NOTARY_KEY_BASE64
password=$(openssl rand -hex 32)
search_list=("$keychain")
while IFS= read -r path; do
  search_list+=("$path")
done < <(security list-keychains -d user | sed -E 's/^[[:space:]]*"//; s/"$//')
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$work/certificate.p12" -k "$keychain" -P "$VOICEOVER_CERTIFICATE_PASSWORD" -T /usr/bin/codesign
unset VOICEOVER_CERTIFICATE_PASSWORD
security set-key-partition-list -S apple-tool:,apple: -k "$password" "$keychain" >/dev/null
unset password
security list-keychains -d user -s "${search_list[@]}"
identity=$(security find-identity -v -p codesigning "$keychain" | awk '/"Developer ID Application: / {print $2}')
[[ "$identity" =~ ^[0-9A-Fa-f]{40}$ ]] || {
  echo "Expected one valid Developer ID Application identity." >&2
  exit 1
}

sign() {
  codesign --force --timestamp --options runtime --sign "$identity" "$@"
}

umask 022
framework="$app/Contents/Frameworks/Sparkle.framework"
sparkle="$framework/Versions/B"
sign "$sparkle/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$sparkle/XPCServices/Downloader.xpc"
sign "$sparkle/Autoupdate"
sign "$sparkle/Updater.app"
sign "$framework"
sign "$app"
codesign --verify --deep --strict "$app"

credentials=(--key "$work/notary.p8" --key-id "$VOICEOVER_NOTARY_KEY_ID")
if [[ -n "${VOICEOVER_NOTARY_ISSUER:-}" ]]; then
  credentials+=(--issuer "$VOICEOVER_NOTARY_ISSUER")
fi
ditto -c -k --sequesterRsrc --keepParent "$app" "$work/submission.zip"
xcrun notarytool submit "$work/submission.zip" "${credentials[@]}" --wait --output-format json > "$work/result.json"
if [[ "$(plutil -extract status raw -o - "$work/result.json")" != Accepted ]]; then
  plutil -p "$work/result.json" >&2
  exit 1
fi
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose "$app"

mkdir release
archive="Screen-Reader-Lab-$MARKETING_VERSION.zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "release/$archive"
(cd release && shasum -a 256 "$archive" > "$archive.sha256")
