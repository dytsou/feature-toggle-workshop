#!/bin/sh
set -eu
VERIFY_ROOT=${VERIFY_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)}
. "$VERIFY_ROOT/scripts/lib/verify/flagr.sh"
. "$VERIFY_ROOT/scripts/lib/verify/http.sh"
[ "${1:-}" = 5.1 ] || exit 2
bonus_ready() {
config=$(flagr_configuration)
[ "$(printf '%s' "$config" | jq -r '.enabled')" = true ] || {
  printf 'Bonus 5.1: enable Live; only general should be disabled.\n' >&2
  return 1
}
general=$(flagr_general_segment "$config") || {
  printf 'Bonus 5.1: keep one unconstrained general segment at 100%% rollout.\n' >&2
  return 1
}
flagr_general_control_distribution "$general" || {
  printf 'Bonus 5.1: set general distribution to 100%% control, 0%% health_center.\n' >&2
  return 1
}
for entity in alice bob; do
  [ "$(flagr_variant "$entity")" = health_center ] || {
    printf 'Bonus 5.1: %s must keep health_center; put SRE/Beta before general.\n' "$entity" >&2
    return 1
  }
done
for entity in carol user_001 user_050 user_100; do
  [ "$(flagr_variant "$entity")" = control ] || {
    printf 'Bonus 5.1: %s must evaluate to control.\n' "$entity" >&2
    return 1
  }
done
}
poll_until bonus_ready || exit 1
printf 'BONUS 5.1 PASS\n'
