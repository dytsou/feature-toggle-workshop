#!/bin/sh
set -eu
VERIFY_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
. "$VERIFY_ROOT/scripts/lib/verify/core.sh"
verify_begin 4
parse_bonus_args "$@"
[ "${BONUS_REQUESTED:-0}" -eq 0 ] || { run_requested_bonuses; exit $?; }
report_if_past_checkpoint
config=$(flagr_configuration)
[ "$(printf '%s' "$config" | jq -r '.enabled')" = true ] ||
  verify_fail 'live flag for Canary' 'flag disabled' canary 'OpenFlagr enabled setting' 'Enable Live before testing the distribution.'
general_segment=$(flagr_general_segment "$config" 2>/dev/null || true)
[ -n "$general_segment" ] || verify_fail 'one 100% catch-all general segment' "$(flagr_catch_all_summary "$config")" canary 'OpenFlagr flag configuration' 'Keep exactly one segment without constraints (general) at rollout 100 and press its Save; change only its Distribution -> Edit.'
canary_targeting_ready() {
  for entity in alice bob; do
    evaluation=$(flagr_evaluate "$entity") || return 1
    segment_id=$(printf '%s' "$evaluation" | jq -er 'select(.variantKey == "health_center") | .segmentID') || return 1
    printf '%s' "$config" | jq -e --argjson id "$segment_id" '
      any(.segments[]?; .id == $id and ((.constraints // []) | length > 0) and
        (.rolloutPercent | tonumber) == 100 and
        any(.distributions[]?; .variantKey == "health_center" and (.percent | tonumber) == 100))' >/dev/null || return 1
  done
}
poll_until canary_targeting_ready ||
  verify_fail 'Alice and Bob enabled before Canary' 'targeting incomplete' canary 'SRE/Beta evaluation' 'Complete Checkpoint 3: keep SRE and Beta before general, both with 100% health_center.'
control_weight=$(printf '%s' "$general_segment" | jq -r '.. | objects | if has("variantKey") and has("percent") then select(.variantKey == "control") | .percent elif has("variant") and has("weight") then select(.variant == "control") | .weight else empty end' | head -n1)
health_weight=$(printf '%s' "$general_segment" | jq -r '.. | objects | if has("variantKey") and has("percent") then select(.variantKey == "health_center") | .percent elif has("variant") and has("weight") then select(.variant == "health_center") | .weight else empty end' | head -n1)
case "$control_weight/$health_weight" in
  90/10|90.0/10.0) label='CHECKPOINT 4A PASS'; next='Continue to the 50/50 distribution.' ;;
  50/50|50.0/50.0) label='CHECKPOINT 4 CORE PASS'; next='Canary distribution is complete.' ;;
  *) verify_fail 'distribution 90/10 or 50/50' "$control_weight/$health_weight" canary 'read-only OpenFlagr distribution' 'Keep the general segment at 100% and change only its variant distribution.' ;;
esac
flag_id=$(printf '%s' "$config" | jq -r '.id // empty')
[ -n "$flag_id" ] || verify_fail 'numeric flag ID' 'flag ID missing' canary 'OpenFlagr flag' 'Reload the flag and retry. Do not delete it and create another one with the same key.'
distributions=$(printf '%s' "$general_segment" | jq -c '.distributions // []')
expected=$(flagr_canary_health_count "$flag_id" "$distributions") ||
  verify_fail 'health_center count for this flag ID' 'could not read the general distribution' canary 'OpenFlagr distribution' 'Save the general segment Distribution, wait a few seconds, and retry.'
sample_error=
sample_matches_flag() {
  count=0
  sample_error=
  for number in $(seq -w 1 100); do
    variant=$(flagr_variant "user_$number") || {
      sample_error="evaluation failed for user_$number"
      printf 'Canary evaluation failed for user_%s; retry after checking OpenFlagr.\n' "$number" >&2
      return 1
    }
    case "$variant" in
      health_center) count=$((count + 1)) ;;
      control) ;;
      *) sample_error="unexpected variant for user_$number: $variant"
        printf 'Unexpected Canary variant for user_%s: %s\n' "$number" "$variant" >&2
        return 1 ;;
    esac
  done
  [ "$count" -eq "$expected" ]
}
if ! poll_until sample_matches_flag; then
  if [ -n "$sample_error" ]; then actual=$sample_error; else actual="$count/100 health_center"; fi
  verify_fail "$expected/100 health_center for flag ID $flag_id" "$actual" canary 'user_001..user_100 sample' \
    'Wait a few seconds so OpenFlagr reloads, then retry. The count follows this flag ID, so it is not always 10 or 50. If you deleted the flag, restore it (GET /api/v1/flags?deleted=true, then PUT /api/v1/flags/{id}/restore) or run ./scripts/reset.sh. Do not create a new flag with the same key.' || exit 1
fi
first=$(flagr_variant user_001)
for attempt in 2 3 4 5; do
  second=$(flagr_variant user_001)
  [ "$first" = "$second" ] || verify_fail 'sticky assignment for user_001' "$first then $second" stickiness 'five repeated evaluations' 'Do not recreate the entity between requests.'
done
printf 'sample: %s/100 health_center; user_001=%s across five evaluations\n' "$count" "$first"
printf '%s\n%s\n' "$label" "$next"
if [ "$label" = 'CHECKPOINT 4 CORE PASS' ]; then state_record_core "$VERIFY_CHECKPOINT"; fi
