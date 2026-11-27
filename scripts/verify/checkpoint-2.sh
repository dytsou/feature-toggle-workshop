#!/bin/sh
set -eu
VERIFY_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
. "$VERIFY_ROOT/scripts/lib/verify/core.sh"
verify_begin 2
parse_bonus_args "$@"
[ "${BONUS_REQUESTED:-0}" -eq 0 ] || { run_requested_bonuses; exit $?; }
report_if_past_checkpoint
todo=$(gate_checkpoint_todo 1)
if [ -n "$todo" ]; then
  verify_fail 'Checkpoint 1 evaluate and route' "$todo" fallback 'gate response' 'Complete Checkpoint 1 first.'
fi
[ "$(flagr_variant alice)" = health_center ] ||
  verify_fail 'Alice enabled before outage' 'Alice not enabled' fallback 'preflight evaluation' 'Complete Checkpoint 1 first.'
# Only count Gate log lines written during this outage, not earlier runs.
outage_started=$(date -u +%Y-%m-%dT%H:%M:%SZ)
stop_temporarily flagr
body=$(mktemp)
headers=$(mktemp)
status=$(curl --connect-timeout 2 --max-time 5 --silent --show-error --dump-header "$headers" --output "$body" --write-out '%{http_code}' "$(workshop_health_url)/?as=alice" || true)
todo=$(grep -F 'checkpoint 2: TODO:' "$body" | head -n 1 || true)
if [ -n "$todo" ]; then
  verify_fail 'filled fallback' "$todo" fallback 'gate response' "$todo"
fi
todo=$(grep -F 'checkpoint 1: TODO:' "$body" | head -n 1 || true)
if [ -n "$todo" ]; then
  verify_fail 'Checkpoint 1 evaluate and route' "$todo" fallback 'gate response' 'Complete Checkpoint 1 first.'
fi
[ "$status" = 403 ] || verify_fail 'HTTP 403 safe fallback' "HTTP $status" fallback "route_status=$status body_bytes=$(wc -c < "$body")" 'Stop only OpenFlagr and rerun the checkpoint verifier.'
grep -q 'Early Access' "$body" || verify_fail 'Early Access body' 'different response body' fallback "route_status=$status body_bytes=$(wc -c < "$body")" 'Keep the shared denial page unchanged.'
grep -iq '^X-Feature-Fallback: true' "$headers" || verify_fail 'fallback=true' 'fallback diagnostic missing' fallback 'response headers' 'Check that the Gate classifies the control-plane failure.'
reason=$(docker compose logs --since "$outage_started" gate | sed -n 's/.*fallback reason=\([a-z_]*\) variant=control.*/\1/p' | tail -n1)
case "$reason" in transport|timeout) printf 'fallback reason=%s; effective variant=control\n' "$reason" ;;
  *) verify_fail 'transport or timeout fallback' 'missing normalized cause' fallback 'Gate logs' 'Rerun the verifier; if it fails again, check docker compose logs --tail=20 gate.' ;; esac
rm -f "$body" "$headers"
verify_core_pass
