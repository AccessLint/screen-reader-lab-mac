#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

root=$(cd "$(dirname "$0")/.." && pwd -P)
source "$root/scripts/deployment-target.sh"
swiftc=(xcrun swiftc -target "$host_target" -parse-as-library -swift-version 6 -warnings-as-errors)
source_file="$root/Sources/HostedSetup.swift"
menu_file="$root/Sources/ApplicationMenu.swift"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$root/scripts/prepare-sparkle.sh" "$work/sparkle"
"${swiftc[@]}" -F "$work/sparkle" -typecheck "$root"/Sources/*.swift
"${swiftc[@]}" "$menu_file" "$root/Tests/KeyViewLoop.swift" "$root/Tests/ApplicationMenuTests.swift" -o "$work/menu-tests"
verify_deployment_target "$work/menu-tests"
"$work/menu-tests"
"${swiftc[@]}" -D SETUP_TESTS -F "$work/sparkle" -Xlinker -rpath -Xlinker "$work/sparkle" \
  "$root"/Sources/*.swift "$root/Tests/KeyViewLoop.swift" "$root/Tests/SetupAccessibilityTests.swift" -o "$work/setup-tests"
verify_deployment_target "$work/setup-tests"
"$work/setup-tests"
"${swiftc[@]}" -D PROBE "$source_file" -o "$work/probe"
verify_deployment_target "$work/probe"

runtime="$work/Test Runtime"
mkdir -p "$runtime/scripts"
echo '{"interfaceVersion":1}' > "$runtime/release.json"
if "$work/probe" "$runtime" 17 sync 2>"$work/error"; then exit 1; fi
[[ "$(cat "$work/error")" = incompatible_version ]] || exit 1
echo '{"interfaceVersion":1,"supportsWorkerSync":true}' > "$runtime/release.json"
if "$work/probe" "$runtime" 17 sync --renew 2>"$work/error"; then exit 1; fi
[[ "$(cat "$work/error")" = incompatible_version ]] || exit 1
echo '{"interfaceVersion":1,"supportsWorkerSync":true,"supportsPairingRenewal":true}' > "$runtime/release.json"
cat > "$runtime/scripts/screen-reader-lab" <<'LAUNCHER'
#!/bin/bash
set -eu
[[ $1 = hosted ]] || exit 2
shift
if [[ $1 = stop ]]; then
  [[ $# = 1 && ! -t 0 ]] || exit 2
  echo 'private runtime output' >&2
  [[ $SCENARIO = idle ]] || exit 1
  exit 0
fi
[[ $1 = --jsonl && $2 = 1 && ${!#} = --preview && ! -t 0 ]] || exit 2
event() {
  printf '{"version":1,"operationId":"%s","targetId":"accesslint-voiceover-hosted",%s}\n' "$id" "$1"
}
id=$3
if [[ -n ${GUIDE_ACTIONS:-} ]]; then
  IFS='|' read -r expected result < "$0.guide"
  [[ "${*:4}" = "$expected --preview" ]] || exit 2
  sed -i '' '1d' "$0.guide"
  case "$result" in
    verified) event '"type":"completed","cursorVerified":true' ;;
    unverified) event '"type":"completed","cursorVerified":false' ;;
    connected)
      event '"type":"progress","step":"connecting"'
      event '"type":"sync","state":"connected"'
      ;;
    *) event "\"type\":\"permissionRequired\",\"permission\":\"$result\"" ;;
  esac
  exit 0
fi
case "$4" in
  sync)
    [[ $5 = 17 ]] || exit 2
    shift 5
    event '"type":"progress","step":"checking"'
    case "$SCENARIO" in
      retry-busy|retry-locked|retry-desktop|retry-test)
        if [[ ! -e "$0.$SCENARIO" ]]; then
          [[ "$*" = '--resume --request automation --preview' ]] || exit 2
          touch "$0.$SCENARIO"
          case "$SCENARIO" in
            retry-busy) event '"type":"sync","state":"busy"'; exit 0 ;;
            retry-locked) event '"type":"failed","code":"lifecycle_busy"'; exit 1 ;;
            retry-test) event '"type":"failed","code":"test_active"'; exit 1 ;;
            retry-desktop) event '"type":"failed","code":"desktop_unavailable"'; exit 1 ;;
          esac
        fi
        SCENARIO=resume
        ;;
    esac
    case "$SCENARIO" in
      cleanup_safari|cleanup_required)
        [[ "$*" = '--renew --preview' && ! -e "$0.$SCENARIO" ]] || exit 2
        touch "$0.$SCENARIO"
        event "\"type\":\"failed\",\"code\":\"$SCENARIO\""
        exit 1
        ;;
      renew|renew-busy)
        [[ "$*" = '--renew --preview' ]] || exit 2
        if [[ "$SCENARIO" = renew-busy ]]; then
          event '"type":"failed","code":"desktop_unavailable"'
          exit 1
        fi
        event '"type":"progress","step":"updating"'
        event '"type":"sync","state":"unpaired"'
        ;;
      busy-revoked)
        [[ "$*" = --preview ]] || exit 2
        if [[ -e "$0.busy-revoked" ]]; then
          event '"type":"failed","code":"pairing_revoked"'
          exit 1
        fi
        touch "$0.busy-revoked"
        event '"type":"sync","state":"busy"'
        ;;
      busy)
        echo attempt >> "$0.busy"
        [[ "$(grep -c attempt "$0.busy")" -le 13 ]] || exit 2
        event '"type":"sync","state":"busy"'
        ;;
      absent|stopped|unpaired|paused)
        [[ "$*" = --preview ]] || exit 2
        event "\"type\":\"sync\",\"state\":\"$SCENARIO\""
        ;;
      current|update|start|resume|request|resume-request)
        case "$SCENARIO" in
          start) [[ "$*" = '--start --preview' ]] || exit 2 ;;
          resume) [[ "$*" = '--resume --preview' ]] || exit 2 ;;
          request) [[ "$*" = '--request automation --preview' ]] || exit 2 ;;
          resume-request) [[ "$*" = '--resume --request accessibility --preview' ]] || exit 2 ;;
          *) [[ "$*" = --preview ]] || exit 2 ;;
        esac
        if [[ "$SCENARIO" != current ]]; then
          event '"type":"progress","step":"installing"'
          event '"type":"progress","step":"updating"'
        fi
        event '"type":"progress","step":"connecting"'
        event '"type":"sync","state":"connected"'
        ;;
      permission) event '"type":"permissionRequired","permission":"accessibility"' ;;
      pairing) event '"type":"progress","step":"pairing"' ;;
      creating) event '"type":"progress","step":"creating"' ;;
      premature) event '"type":"sync","state":"connected"' ;;
      invalid-state) event '"type":"sync","state":"paired"' ;;
      incorrect-completion) event '"type":"completed","cursorVerified":true' ;;
      failed-exit)
        event '"type":"sync","state":"unpaired"'
        exit 1
        ;;
      signaled)
        event '"type":"failed","code":"pairing_revoked"'
        kill -TERM "$$"
        ;;
      *)
        event "\"type\":\"failed\",\"code\":\"$SCENARIO\""
        exit 1
        ;;
    esac
    ;;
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
    [[ "$#" = 7 && $5 = --build && $6 = 17 ]] || exit 2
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

probe() {
  "$work/probe" "$runtime" 17 "$@"
}

SCENARIO=idle probe stop >"$work/output" 2>"$work/error"
[[ ! -s "$work/output" && ! -s "$work/error" ]] || exit 1
if SCENARIO=busy probe stop >"$work/output" 2>"$work/error"; then exit 1; fi
[[ ! -s "$work/output" && ! -s "$work/error" ]] || exit 1

for build in 0 01 -1 1234567890123456; do
  if "$work/probe" "$runtime" "$build" sync 2>"$work/error"; then exit 1; fi
  [[ "$(cat "$work/error")" = invalid_arguments ]] || exit 1
done
for scenario in absent stopped unpaired paused; do
  [[ "$(SCENARIO=$scenario probe sync)" = "$scenario" ]] || exit 1
done
for scenario in current update; do
  [[ "$(SCENARIO=$scenario probe sync)" = connected ]] || exit 1
done
[[ "$(SCENARIO=start probe sync --start)" = connected ]] || exit 1
[[ "$(SCENARIO=resume probe sync --resume)" = connected ]] || exit 1
[[ "$(SCENARIO=renew probe sync --renew)" = unpaired ]] || exit 1
for scenario in cleanup_safari cleanup_required; do
  if SCENARIO=$scenario probe sync --renew 2>"$work/error"; then exit 1; fi
  [[ "$(cat "$work/error")" = "$scenario" ]] || exit 1
done
if SCENARIO=renew-busy probe sync --renew 2>"$work/error"; then exit 1; fi
[[ "$(cat "$work/error")" = desktop_unavailable ]] || exit 1
if SCENARIO=busy-revoked probe sync 2>"$work/error"; then exit 1; fi
[[ "$(cat "$work/error")" = pairing_revoked ]] || exit 1
for run in {1..5}; do
  : > "$runtime/scripts/screen-reader-lab.busy"
  if SCENARIO=busy probe sync 2>"$work/error"; then exit 1; fi
  if [[ "$(cat "$work/error")" != desktop_unavailable ||
    "$(grep -c attempt "$runtime/scripts/screen-reader-lab.busy")" != 13 ]]; then
    echo "The busy runtime did not complete 13 attempts on run $run." >&2
    exit 1
  fi
done
[[ "$(SCENARIO=permission probe sync)" = accessibility ]] || exit 1
[[ "$(SCENARIO=request probe sync --request automation)" = connected ]] || exit 1
[[ "$(SCENARIO=resume-request probe sync --resume --request accessibility)" = connected ]] || exit 1
for scenario in retry-busy retry-locked retry-desktop retry-test; do
  [[ "$(SCENARIO=$scenario probe sync --resume --request automation)" = connected ]] || exit 1
done
for scenario in pairing creating premature invalid-state incorrect-completion failed-exit signaled worker_unknown \
  update_failed update_rolled_back recovery_required connection_unconfirmed pairing_revoked; do
  if SCENARIO=$scenario probe sync >"$work/output" 2>"$work/error"; then
    echo "The app accepted an invalid sync result ($scenario)." >&2
    exit 1
  fi
  case "$scenario" in
    pairing|creating|premature|invalid-state|incorrect-completion|failed-exit|signaled) expected=runtime_unavailable ;;
    *) expected=$scenario ;;
  esac
  [[ ! -s "$work/output" && "$(cat "$work/error")" = "$expected" ]] || exit 1
done
[[ "$(probe setup)" = screen-recording ]] || exit 1
[[ "$(probe authorize screen-recording)" = verified ]] || exit 1
[[ "$(probe download-details)" = *"guide you through granting"* ]] || exit 1
guide="$runtime/scripts/screen-reader-lab.guide"
cat > "$guide" <<'STEPS'
setup|voiceover-applescript
authorize voiceover-applescript|voiceover-applescript
authorize voiceover-applescript|screen-recording
authorize screen-recording|screen-recording
verify|verified
STEPS
[[ "$(GUIDE_ACTIONS='settings settings' probe setup)" = $'voiceover-applescript\nscreen-recording\nverified' && ! -s "$guide" ]] || exit 1

echo '{"interfaceVersion":1,"supportsWorkerSync":true,"supportsPairingRenewal":true,"supportsPermissionSettings":true,"provisionsGuestPermissions":true}' > "$runtime/release.json"
details=$(probe download-details)
for phrase in "Automation" "Accessibility" "AppleScript" "Screen Recording" "automatic reading" "privacy settings stay unchanged"; do
  [[ "$details" = *"$phrase"* ]] || exit 1
done
echo 'setup|verified' > "$guide"
[[ "$(GUIDE_ACTIONS=cancel probe setup)" = verified && ! -s "$guide" ]] || exit 1
echo 'setup|unverified' > "$guide"
if GUIDE_ACTIONS=cancel probe setup >"$work/output" 2>"$work/error"; then exit 1; fi
[[ ! -s "$work/output" && "$(cat "$work/error")" = runtime_unavailable && ! -s "$guide" ]] || exit 1

cat > "$guide" <<'STEPS'
setup|automation
authorize automation|automation
verify|automation
settings automation|automation
verify|accessibility
authorize accessibility|accessibility
settings accessibility|accessibility
verify|voiceover-applescript
authorize voiceover-applescript|voiceover-applescript
settings voiceover-applescript|screen-recording
authorize screen-recording|screen-recording
settings screen-recording|screen-recording
verify|verified
STEPS
steps=$(GUIDE_ACTIONS='poll settings poll settings poll settings settings poll' probe setup)
[[ "$steps" = $'automation\naccessibility\nvoiceover-applescript\nscreen-recording\nverified' && ! -s "$guide" ]] || exit 1

cat > "$guide" <<'STEPS'
sync 17 --resume|accessibility
sync 17 --resume --request accessibility|accessibility
sync 17 --resume --settings accessibility|accessibility
sync 17 --resume|connected
STEPS
[[ "$(GUIDE_ACTIONS='settings poll' probe sync --resume)" = $'accessibility\nconnected' && ! -s "$guide" ]] || exit 1

cat > "$guide" <<'STEPS'
setup|automation
authorize automation|automation
STEPS
if GUIDE_ACTIONS=cancel probe setup >"$work/output" 2>"$work/error"; then exit 1; fi
[[ "$(cat "$work/output")" = automation && "$(cat "$work/error")" = cancelled && ! -s "$guide" ]] || exit 1
if probe verify 2>"$work/error"; then
  echo 'The app accepted a response for another operation.' >&2
  exit 1
fi
[[ "$(cat "$work/error")" = runtime_unavailable ]] || exit 1
[[ "$(SCENARIO=approved probe connect)" = $'pairing\nconnected https://app.accesslint.com/settings/voiceover_workers/chat' ]] || exit 1
for scenario in denied expired wrong-origin cursor-only dns unconfirmed; do
  if SCENARIO=$scenario probe connect >"$work/output" 2>"$work/error"; then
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
echo 'Worker updates, setup and pairing passed with a simulated runtime.'
