#!/bin/sh
set -eu
VERIFY_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
. "$VERIFY_ROOT/scripts/lib/verify/core.sh"
verify_begin 3
parse_bonus_args "$@"
[ "${BONUS_REQUESTED:-0}" -eq 0 ] || { run_requested_bonuses; exit $?; }
report_if_past_checkpoint
targeting_ready() {
  alice=$(flagr_variant alice)
  bob=$(flagr_variant bob)
  carol=$(flagr_variant carol)
  { [ "$alice" = health_center ] && [ "$bob" = control ] && [ "$carol" = control ]; } ||
    { [ "$alice" = health_center ] && [ "$bob" = health_center ] && [ "$carol" = control ]; }
}
poll_until targeting_ready || true
alice=$(flagr_variant alice)
bob=$(flagr_variant bob)
carol=$(flagr_variant carol)
if [ "$alice" = health_center ] && [ "$bob" = control ] && [ "$carol" = control ]; then
  assert_dashboard alice
  assert_http_status "$(workshop_health_url)/?as=bob" 403
  assert_http_status "$(workshop_health_url)/?as=carol" 403
  printf 'CHECKPOINT 3A PASS (Alice only)\n'
  config=$(flagr_configuration 2>/dev/null) || config=''
  shadowed=''
  [ -z "$config" ] || shadowed=$(flagr_shadowed_segments "$config" | paste -sd, - || true)
  if [ -n "$shadowed" ]; then
    printf 'Alice is enabled, but segment %s is below general and never matches.\n' "$shadowed"
    printf 'Move it above general with the segment arrows, press Reorder, then rerun.\n'
  else
    printf 'Next: add the Beta segment so Bob is enabled too, then rerun this verifier for the Checkpoint 3 core pass.\n'
  fi
  exit 0
fi
if [ "$alice" = health_center ] && [ "$bob" = health_center ] && [ "$carol" = control ]; then
  assert_dashboard alice
  assert_dashboard bob
  assert_http_status "$(workshop_health_url)/?as=carol" 403
  verify_core_pass
  exit 0
fi
verify_fail 'Alice and Bob health_center; Carol control' "alice=$alice bob=$bob carol=$carol" targeting 'direct evaluation' 'Configure the SRE and Beta segments before general users.'
