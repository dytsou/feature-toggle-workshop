#!/bin/sh
set -eu
VERIFY_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
. "$VERIFY_ROOT/scripts/lib/verify/core.sh"
verify_begin 1
parse_bonus_args "$@"
[ "${BONUS_REQUESTED:-0}" -eq 0 ] || { run_requested_bonuses; exit $?; }
report_if_past_checkpoint
todo=$(gate_checkpoint_todo 1)
if [ -n "$todo" ]; then
  verify_fail 'filled evaluate and route' "$todo" evaluation 'gate response' "$todo"
fi
alice_ready() { [ "$(flagr_variant alice)" = health_center ]; }
poll_until alice_ready || verify_fail 'alice evaluates to health_center' "$(flagr_variant alice)" evaluation 'entity=alice' 'Create and enable the service_health_center flag.'
assert_dashboard alice
for entity in bob carol user_001; do
  [ "$(flagr_variant "$entity")" = control ] || verify_fail 'only Alice enabled' "$entity enabled" targeting 'direct evaluation' 'Add the SRE constraint; do not use a catch-all health_center segment.'
  assert_http_status "$(workshop_health_url)/?as=$entity" 403
done
verify_core_pass
