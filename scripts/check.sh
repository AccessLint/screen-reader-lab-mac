#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

root=$(cd "$(dirname "$0")/.." && pwd -P)
source_file="$root/Sources/HostedSetup.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$root/scripts/prepare-sparkle.sh" "$work/sparkle"
xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors -F "$work/sparkle" -typecheck "$source_file"
xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors -D PROBE "$source_file" -o "$work/probe"

runtime="$work/Test Runtime"
mkdir -p "$runtime/scripts"
echo '{"interfaceVersion":1}' > "$runtime/release.json"
cat > "$runtime/scripts/voiceover-hosted" <<'LAUNCHER'
#!/bin/bash
set -eu
[[ $1 = --jsonl && $2 = 1 && ${!#} = --preview && ! -t 0 ]] || exit 2
event() {
  printf '{"version":1,"operationId":"%s","targetId":"accesslint-voiceover-hosted",%s}\n' "$id" "$1"
}
id=$3
case "$4" in
  setup)
    event '"type":"progress","step":"creating","diskPercent":42'
    event '"type":"permissionRequired","permission":"screen-recording"'
    ;;
  authorize)
    [[ $5 = screen-recording ]] || exit 2
    event '"type":"completed","cursorVerified":true'
    ;;
  verify)
    id=unrelated
    event '"type":"completed","cursorVerified":true'
    ;;
esac
LAUNCHER
chmod +x "$runtime/scripts/voiceover-hosted"

[[ "$("$work/probe" "$runtime" setup)" = screen-recording ]]
[[ "$("$work/probe" "$runtime" authorize screen-recording)" = verified ]]
if "$work/probe" "$runtime" verify 2>"$work/error"; then
  echo 'The app accepted a response for another operation.' >&2
  exit 1
fi
[[ "$(cat "$work/error")" = runtime_unavailable ]]
echo 'Setup client passed with a simulated runtime.'
