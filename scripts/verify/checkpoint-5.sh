#!/bin/sh
set -eu
VERIFY_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
. "$VERIFY_ROOT/scripts/lib/verify/core.sh"

# Carol and these synthetic users fall through to the unconstrained general
# segment. Alice and Bob stay on SRE/Beta, so they are not part of this check.
CHECKPOINT5A_ENTITIES='carol user_001 user_050 user_100'
# Kill switch sample. Used by mitigation (5B) and the core pass.
CHECKPOINT5_KILL_ENTITIES='alice bob carol user_001'

checkpoint5a_ready() {
  checkpoint5a_failure=unavailable
  checkpoint5a_actual='OpenFlagr unavailable'
  config=$(flagr_configuration) || return 1
  if [ "$(printf '%s' "$config" | jq -r '.enabled')" != true ]; then
    checkpoint5a_failure=disabled
    checkpoint5a_actual='flag disabled'
    return 1
  fi
  general=$(flagr_general_segment "$config" 2>/dev/null || true)
  if [ -z "$general" ]; then
    checkpoint5a_failure=segment
    checkpoint5a_actual=$(flagr_catch_all_summary "$config")
    return 1
  fi
  if ! flagr_general_control_distribution "$general"; then
    checkpoint5a_failure=distribution
    checkpoint5a_actual=$(printf '%s' "$general" | jq -r '[.distributions[]? | "\(.variantKey) \(.percent)%"] | join(", ")')
    [ -n "$checkpoint5a_actual" ] || checkpoint5a_actual='distribution is not 100% control'
    return 1
  fi
  for entity in $CHECKPOINT5A_ENTITIES; do
    variant=$(flagr_variant "$entity") || {
      checkpoint5a_failure=evaluation
      checkpoint5a_actual="$entity evaluation failed"
      return 1
    }
    if [ "$variant" != control ]; then
      checkpoint5a_failure=evaluation
      checkpoint5a_actual="$entity=$variant"
      return 1
    fi
  done
  checkpoint5a_failure=
  checkpoint5a_actual=
}

# Live flag, general rollout unchanged at 100%, distribution 100% control.
# Prints CHECKPOINT 5A PASS and does not record a core pass.
checkpoint5a() {
  checkpoint5a_failure=
  checkpoint5a_actual=
  if ! poll_until checkpoint5a_ready; then
    case "$checkpoint5a_failure" in
      unavailable) exit 1 ;;
      disabled)
        verify_fail 'Flag stays Live' "$checkpoint5a_actual" distribution 'OpenFlagr enabled setting' \
          '5A keeps the flag Live. If you already switched it to Off, run ./scripts/verify/checkpoint-5.sh again: it prints CHECKPOINT 5B PASS while Kuma is still stopped, and CHECKPOINT 5 CORE PASS when Kuma is healthy.' || exit 1
        ;;
      segment)
        verify_fail 'one general segment at rollout 100% whose distribution is 100% control and 0% health_center' \
          "$checkpoint5a_actual" distribution 'OpenFlagr general segment' \
          'Keep one general segment with no constraint. Leave rollout at 100%. Set its distribution to 100% control and 0% health_center, then press Save. Keep the flag Live.' || exit 1
        ;;
      evaluation)
        verify_fail 'Carol and the general users all get control' "$checkpoint5a_actual" evaluation 'flag evaluation' \
          'Carol, user_001, user_050, and user_100 should all get control. Confirm the general distribution is saved as 100% control and 0% health_center, wait a few seconds, and run this again.' || exit 1
        ;;
      *)
        verify_fail 'general distribution is 100% control and 0% health_center' \
          "${checkpoint5a_actual:-distribution is not 100% control}" distribution 'OpenFlagr general segment' \
          'Set the general segment distribution to 100% control and 0% health_center. Leave rollout at 100 and press Save. Keep the flag Live. Do not switch it to Off yet.' || exit 1
        ;;
    esac
    exit 1
  fi
  state_record_phase 5 5A pass
  printf 'CHECKPOINT 5A PASS\n'
  if ! kuma_healthy; then
    printf '%s\n' 'Next: Kuma is down and the flag is still Live. Switch the flag from Live to Off, leave Kuma stopped, and run ./scripts/verify/checkpoint-5.sh again. Expect CHECKPOINT 5B PASS.'
  fi
}

# Flag Off while Uptime Kuma is still stopped or unhealthy: mitigation, not the
# real fix. Prints CHECKPOINT 5B PASS and does not record a core pass.
checkpoint5b_ready() {
  checkpoint5b_failure=unavailable
  checkpoint5b_actual='OpenFlagr unavailable'
  config=$(flagr_configuration) || return 1
  if [ "$(printf '%s' "$config" | jq -r '.enabled')" != false ]; then
    checkpoint5b_failure=live
    checkpoint5b_actual='flag still Live'
    return 1
  fi
  for entity in $CHECKPOINT5_KILL_ENTITIES; do
    variant=$(flagr_variant "$entity") || {
      checkpoint5b_failure=evaluation
      checkpoint5b_actual="$entity evaluation failed"
      return 1
    }
    if [ "$variant" != control ]; then
      checkpoint5b_failure=evaluation
      checkpoint5b_actual="$entity=$variant"
      return 1
    fi
  done
  checkpoint5b_failure=
  checkpoint5b_actual=
}

checkpoint5b() {
  checkpoint5b_failure=
  checkpoint5b_actual=
  if ! poll_until checkpoint5b_ready; then
    case "$checkpoint5b_failure" in
      unavailable) exit 1 ;;
      live)
        verify_fail 'Flag is Off' "$checkpoint5b_actual" kill-switch 'OpenFlagr enabled setting' \
          'The flag is still Live. Switch it from Live to Off, leave Kuma stopped, and run ./scripts/verify/checkpoint-5.sh again.' || exit 1
        ;;
      *)
        verify_fail 'alice, bob, carol, and user_001 all get control' \
          "${checkpoint5b_actual:-evaluation failed}" kill-switch 'flag evaluation' \
          'Someone still gets health_center. Confirm the flag is switched from Live to Off. These four people should all be control. Reload and you should see Early Access, not an error page.' || exit 1
        ;;
    esac
    exit 1
  fi
  for entity in $CHECKPOINT5_KILL_ENTITIES; do
    url="$(workshop_health_url)/?as=$entity"
    actual=$(http_status "$url")
    [ "$actual" = 403 ] || verify_fail 'Early Access (HTTP 403)' "HTTP $actual" http "route=$url" \
      'This is still an error page, not Early Access. Confirm the flag is switched from Live to Off, and reload the URL that includes ?as=. Leave Kuma stopped.' || exit 1
  done
  state_record_phase 5 5B pass
  printf 'CHECKPOINT 5B PASS\n'
  printf '%s\n' 'Next: run docker compose start kuma, then run ./scripts/doctor.sh until it prints doctor: checkpoint0 ready. Keep the flag Off, then run ./scripts/verify/checkpoint-5.sh. Expect CHECKPOINT 5 CORE PASS.'
}

verify_begin 5
parse_bonus_args "$@"
if [ "${BONUS_REQUESTED:-0}" -eq 1 ]; then run_requested_bonuses; exit $?; fi
report_if_past_checkpoint
config=$(flagr_configuration)
enabled=$(printf '%s' "$config" | jq -r '.enabled')
# The same command serves three moments. Live + general 100% control is 5A.
# Off while Kuma is stopped or unhealthy is 5B (mitigation, not a core pass).
# Off while Kuma is healthy is the core kill switch. Core requires that health
# so the mitigation step cannot be recorded as CHECKPOINT 5 CORE PASS.
if [ "$enabled" = true ]; then
  checkpoint5a
  exit 0
fi
[ "$enabled" = false ] ||
  verify_fail 'flag disabled globally' 'flag still enabled' kill-switch 'OpenFlagr enabled setting' 'Click the Live switch next to the flag Save button so it shows Off; it saves immediately.'
if ! kuma_healthy; then
  checkpoint5b
  exit 0
fi
kill_switch_ready() {
  for entity in $CHECKPOINT5_KILL_ENTITIES; do
    [ "$(flagr_variant "$entity")" = control ] || return 1
  done
}
poll_until kill_switch_ready || {
  for entity in $CHECKPOINT5_KILL_ENTITIES; do
    variant=$(flagr_variant "$entity")
    [ "$variant" = control ] || verify_fail 'global control variant' "$entity=$variant" kill-switch 'flag evaluation' 'Disable the flag globally.'
  done
}
for entity in $CHECKPOINT5_KILL_ENTITIES; do
  assert_http_status "$(workshop_health_url)/?as=$entity" 403
done
kuma_healthy ||
  verify_fail 'Uptime Kuma healthy' 'kuma stopped or unhealthy' kill-switch 'docker compose exec kuma extra/healthcheck' \
    'Run docker compose start kuma and ./scripts/doctor.sh until it prints doctor: checkpoint0 ready. Keep the flag Off and rerun ./scripts/verify/checkpoint-5.sh. While Kuma is stopped, this command prints CHECKPOINT 5B PASS.'
verify_core_pass
