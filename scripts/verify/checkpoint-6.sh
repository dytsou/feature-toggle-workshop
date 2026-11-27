#!/bin/sh
set -eu
VERIFY_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
. "$VERIFY_ROOT/scripts/lib/verify/core.sh"

# Release sample. Alice and Bob are SRE/Beta; Carol and the synthetic users
# fall through to general. All of them must see health_center once the flag is
# fully on.
CHECKPOINT6A_ENTITIES='alice bob carol user_001 user_050 user_100'

# The active Compose file still defines gate. An orphan container with the
# service already removed is the core path, not 6A.
gate_service_present() {
  compose config --services 2>/dev/null | grep -qx gate
}

flag_list_count() {
  flags=$(curl --fail --silent --show-error \
    --connect-timeout "${VERIFY_CONNECT_TIMEOUT_SECONDS:-2}" \
    --max-time "${VERIFY_REQUEST_TIMEOUT_SECONDS:-5}" \
    "$(workshop_flagr_url)/api/v1/flags?key=service_health_center") || return 1
  printf '%s' "$flags" | jq -e 'if type == "array" then length else empty end'
}

# Gate still present and the teaching flag still exists: the release is on.
# Prints CHECKPOINT 6A PASS and does not record a core pass.
checkpoint6a_ready() {
  checkpoint6a_failure=unavailable
  checkpoint6a_actual='OpenFlagr unavailable'
  config=$(flagr_configuration) || return 1
  if [ "$(printf '%s' "$config" | jq -r '.enabled')" != true ]; then
    checkpoint6a_failure=disabled
    checkpoint6a_actual='flag Off'
    return 1
  fi
  if ! flagr_release_distribution "$config"; then
    checkpoint6a_failure=distribution
    checkpoint6a_actual=$(flagr_segments_summary "$config" 2>/dev/null || true)
    [ -n "$checkpoint6a_actual" ] || checkpoint6a_actual='distribution is not 100% health_center'
    return 1
  fi
  for entity in $CHECKPOINT6A_ENTITIES; do
    variant=$(flagr_variant "$entity") || {
      checkpoint6a_failure=evaluation
      checkpoint6a_actual="$entity evaluation failed"
      return 1
    }
    if [ "$variant" != health_center ]; then
      checkpoint6a_failure=evaluation
      checkpoint6a_actual="$entity=$variant"
      return 1
    fi
    url="$(workshop_health_url)/?as=$entity"
    actual=$(http_status "$url") || actual=error
    if [ "$actual" != 200 ]; then
      checkpoint6a_failure=route
      checkpoint6a_actual="$entity HTTP $actual"
      return 1
    fi
  done
  checkpoint6a_failure=
  checkpoint6a_actual=
}

checkpoint6a() {
  checkpoint6a_failure=
  checkpoint6a_actual=
  if ! poll_until checkpoint6a_ready; then
    case "$checkpoint6a_failure" in
      unavailable) exit 1 ;;
      disabled)
        verify_fail 'Flag is Live' "$checkpoint6a_actual" release 'OpenFlagr enabled setting' \
          'The flag is still Off. Switch it back to Live, then set every segment distribution to 100% health_center. Leave rollout at 100 and press Save.' || exit 1
        ;;
      distribution)
        verify_fail 'every segment is rollout 100, 100% health_center, and 0% control' \
          "$checkpoint6a_actual" release 'OpenFlagr segments' \
          'Set every segment distribution to 100% health_center and 0% control. That includes general, and SRE and Beta if they are still there. Leave rollout at 100 and press Save. Keep the flag Live.' || exit 1
        ;;
      *)
        verify_fail 'alice, bob, carol, user_001, user_050, and user_100 are health_center, and the route is not HTTP 403' \
          "${checkpoint6a_actual:-control or HTTP 403}" release 'flag evaluation' \
          'Someone is still control and does not see the dashboard. Confirm the flag is Live and every segment is 100% health_center, then reload the URL that includes ?as=.' || exit 1
        ;;
    esac
    exit 1
  fi
  state_record_phase 6 6A pass
  printf 'CHECKPOINT 6A PASS\n'
  printf '%s\n' 'Next: remove the Gate (compose.yaml, traefik, app and app-go), then delete the flag in OpenFlagr and run ./scripts/verify/checkpoint-6.sh, expecting CHECKPOINT 6 CORE PASS.'
}

verify_begin 6
parse_bonus_args "$@"
[ "${BONUS_REQUESTED:-0}" -eq 0 ] || { run_requested_bonuses; exit $?; }
if gate_service_present; then
  if ! flag_count=$(flag_list_count); then
    printf 'OpenFlagr unavailable; start it and run ./scripts/doctor.sh before retrying.\n' >&2
    exit 1
  fi
  if [ "$flag_count" -ne 0 ]; then
    checkpoint6a
    exit 0
  fi
fi
assert_service_absent gate
if grep -Eiq 'forwardauth|service_health_center|flagr_url' compose.yaml traefik/dynamic.yml traefik/traefik.yml; then
  verify_fail 'no release dependency in active surface' 'release dependency remains' cleanup 'active workspace' 'Remove the Gate request path by hand: delete the gate service from compose.yaml, and remove the gate-auth middleware (the router reference and the forwardAuth block) from traefik/dynamic.yml. Then run docker compose up -d --remove-orphans. ./scripts/apply-solution.sh 6 is the fallback if you fall behind.'
fi
source_left=$(gate_source_remaining "$VERIFY_ROOT")
[ -z "$source_left" ] || verify_fail 'Gate source removed (app/ and app-go/)' "$source_left still exists" cleanup 'Gate source directories' \
  'The Gate source is still on disk. From the repository root run git rm -r -f app app-go && rm -rf app app-go. That deletes the FastAPI Gate in app/ and the Go Gate in app-go/, including their Dockerfiles. Leave fixtures/starter in place. Then rerun ./scripts/verify/checkpoint-6.sh.'
control_plane_ready() {
  flags=$(curl --fail --silent --show-error --connect-timeout 2 --max-time 5 \
    "$(workshop_flagr_url)/api/v1/flags?key=service_health_center")
}
poll_until control_plane_ready || verify_fail 'OpenFlagr reachable before outage' 'control plane not ready' cleanup 'OpenFlagr flag list' 'Start OpenFlagr to check flag deletion before the verifier stops it.'
[ "$(printf '%s' "$flags" | jq 'length')" -eq 0 ] ||
  verify_fail 'teaching flag deleted' 'service_health_center still exists' cleanup 'OpenFlagr flag list' 'In OpenFlagr open the flag, press Delete Flag and Confirm, then rerun this verifier.'
stop_temporarily flagr
for identity in alice bob carol; do
  poll_until assert_dashboard "$identity"
done
verify_core_pass
