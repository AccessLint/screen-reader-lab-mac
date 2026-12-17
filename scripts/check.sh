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
cat > "$runtime/scripts/screen-reader-lab" <<'LAUNCHER'
#!/bin/bash
set -eu
[[ $1 = hosted ]] || exit 2
shift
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
  connect)
    event '"type":"progress","step":"pairing"'
    approval=https://app.accesslint.com/settings/voiceover_workers
    expires=$(( ($(date +%s) + 300) * 1000 ))
    case "$SCENARIO" in
      wrong-origin) approval=https://app.accesslint.com.example.org/settings/voiceover_workers ;;
      expired) expires=1000 ;;
      cursor-only) event '"type":"completed","cursorVerified":true'; exit ;;
    esac
    event "\"type\":\"pairing\",\"userCode\":\"ABCD1234\",\"expiresAt\":$expires,\"verificationURL\":\"$approval\""
    if [[ $SCENARIO = denied ]]; then
      event '"type":"failed","code":"pairing_denied"'
      exit 1
    fi
    event '"type":"progress","step":"provisioning"'
    event '"type":"progress","step":"connecting"'
    if [[ $SCENARIO = dns ]]; then
      event '"type":"failed","code":"connection_unconfirmed","reason":"dns"'
      exit 1
    fi
    if [[ $SCENARIO = unconfirmed ]]; then
      event '"type":"failed","code":"connection_unconfirmed"'
      exit 1
    fi
    event '"type":"completed","connected":true'
    ;;
esac
LAUNCHER
chmod +x "$runtime/scripts/screen-reader-lab"

[[ "$("$work/probe" "$runtime" setup)" = screen-recording ]] || exit 1
[[ "$("$work/probe" "$runtime" authorize screen-recording)" = verified ]] || exit 1
if "$work/probe" "$runtime" verify 2>"$work/error"; then
  echo 'The app accepted a response for another operation.' >&2
  exit 1
fi
[[ "$(cat "$work/error")" = runtime_unavailable ]] || exit 1
[[ "$(SCENARIO=approved "$work/probe" "$runtime" connect)" = $'pairing\nconnected https://app.accesslint.com/settings/voiceover_workers/chat' ]] || exit 1
for scenario in denied expired wrong-origin cursor-only dns unconfirmed; do
  if SCENARIO=$scenario "$work/probe" "$runtime" connect >"$work/output" 2>"$work/error"; then
    echo "The app accepted an invalid connection ($scenario)." >&2
    exit 1
  fi
  case "$scenario" in
    dns) [[ "$(cat "$work/error")" = tunnel_dns_unavailable ]] || exit 1 ;;
    unconfirmed) [[ "$(cat "$work/error")" = connection_unconfirmed ]] || exit 1 ;;
    denied) [[ "$(cat "$work/output")" = pairing && "$(cat "$work/error")" = pairing_denied ]] || exit 1 ;;
    expired) [[ ! -s "$work/output" && "$(cat "$work/error")" = pairing_expired ]] || exit 1 ;;
    *) [[ ! -s "$work/output" && "$(cat "$work/error")" = runtime_unavailable ]] || exit 1 ;;
  esac
done
echo 'Setup and pairing passed with a simulated runtime.'
