#!/bin/sh

if ! command -v workshop_flagr_url >/dev/null 2>&1; then
  if [ -n "${VERIFY_ROOT:-}" ] && [ -f "${VERIFY_ROOT}/scripts/lib/workshop-env.sh" ]; then
    . "${VERIFY_ROOT}/scripts/lib/workshop-env.sh"
  elif [ -f scripts/lib/workshop-env.sh ]; then
    . ./scripts/lib/workshop-env.sh
  fi
fi

flagr_evaluate() {
  entity=$1
  team=general
  beta=false
  case "$entity" in
    alice) team=sre; beta=true ;;
    bob) team=beta; beta=true ;;
  esac
  curl --fail --silent --show-error \
    --connect-timeout "${VERIFY_CONNECT_TIMEOUT_SECONDS:-2}" \
    --max-time "${VERIFY_REQUEST_TIMEOUT_SECONDS:-5}" \
    -H 'Content-Type: application/json' \
    -d "{\"flagKey\":\"service_health_center\",\"entityID\":\"$entity\",\"entityType\":\"user\",\"entityContext\":{\"team\":\"$team\",\"beta\":$beta}}" \
    "$(workshop_flagr_url)/api/v1/evaluation"
}

flagr_variant() {
  response=$(flagr_evaluate "$1") || return 1
  printf '%s' "$response" | jq -er '
    (.variantKey // .variant // "") as $variant |
    if $variant == "" then "control" else $variant end'
}

flagr_configuration() {
  configuration_response=$(curl --fail --silent --show-error \
    --connect-timeout "${VERIFY_CONNECT_TIMEOUT_SECONDS:-2}" \
    --max-time "${VERIFY_REQUEST_TIMEOUT_SECONDS:-5}" \
    "$(workshop_flagr_url)/api/v1/flags?key=service_health_center&preload=true") || {
    printf 'OpenFlagr unavailable; start it and run ./scripts/doctor.sh before retrying.\n' >&2
    return 1
  }
  printf '%s' "$configuration_response" | jq -e 'if type == "array" and length == 1 then .[0] else empty end' || {
    printf 'Cannot find a unique service_health_center flag. Create the flag, set its Key, press Save, then retry.\n' >&2
    return 1
  }
}

# general is the single catch-all segment, with eligibility separate from
# variant weights. Reuse this contract for Canary, Checkpoint 5A, and
# the general kill switch.
flagr_general_segment() {
  printf '%s' "$1" | jq -e '
    [.segments[]? | select((.constraints // []) | length == 0)] |
    if length == 1 and (.[0].rolloutPercent | tonumber) == 100
    then .[0] else empty end'
}

# True when this catch-all segment sends everyone to control: control is 100
# and every other variant weight is 0. A missing health_center row counts as 0.
flagr_general_control_distribution() {
  printf '%s' "$1" | jq -e '
    any(.distributions[]?; .variantKey == "control" and (.percent | tonumber) == 100) and
    all(.distributions[]?; .variantKey == "control" or (.percent | tonumber) == 0)' >/dev/null
}

# True when every segment is rollout 100 and sends everyone to health_center.
# health_center is 100 and every other variant weight is 0. A missing control
# row counts as 0. Checkpoint 6A uses this for general and any SRE or Beta
# segment that is still present.
flagr_release_distribution() {
  printf '%s' "$1" | jq -e '
    (.segments // []) as $segments |
    ($segments | length) > 0 and
    all($segments[];
      (.rolloutPercent | tonumber) == 100 and
      any(.distributions[]?; .variantKey == "health_center" and (.percent | tonumber) == 100) and
      all(.distributions[]?; .variantKey == "health_center" or (.percent | tonumber) == 0))' >/dev/null
}

# OpenFlagr stops at the first matching segment, so a constrained segment ranked
# after the catch-all never matches. Print those segments, one per line.
flagr_shadowed_segments() {
  printf '%s' "$1" | jq -r '
    [(.segments // [])[]] | sort_by(.rank, .id) as $segments |
    ([range(0; $segments | length) |
      select((($segments[.].constraints // []) | length) == 0)] | first) as $catch_all |
    if $catch_all == null then empty else
      $segments[($catch_all + 1):][] | select(((.constraints // []) | length) > 0) |
      (.description // ("#" + (.id | tostring)))
    end'
}

# How many of user_001..user_100 get health_center for this flag ID and
# distribution list. OpenFlagr orders distributions by variantID before
# bucketing; pass the segment's distributions JSON array.
flagr_canary_health_count() {
  flag_id=$1
  rows=$(printf '%s' "$2" | jq -er '
    [ .[]? | {
        variantID: (.variantID // .variantId),
        key: (.variantKey // .variant // ""),
        percent: ((.percent // .weight // 0) | tonumber | floor)
      } | select(.key != "" and .percent > 0) ]
    | if length == 0 then empty
      elif all(.[]; .variantID != null) then sort_by(.variantID)
      else . end
    | .[] | "\(.key)\t\(.percent)"') || return 1
  printf '%s\n' "$rows" | awk -v salt="$flag_id" -f "$VERIFY_ROOT/scripts/lib/verify/canary-buckets.awk"
}

# One line per segment: name, rollout, and variant percents. Used when
# flagr_release_distribution rejects a Checkpoint 6A flag.
flagr_segments_summary() {
  printf '%s' "$1" | jq -r '
    [(.segments // [])[] |
      ((.description // ("#" + (.id | tostring))) +
       " rollout " + (.rolloutPercent | tostring) + "%: " +
       (([.distributions[]? | "\(.variantKey) \(.percent)%"] | join(", ")) // "no distribution"))
    ] | if length == 0 then "no segments" else join("; ") end'
}

# Describe the catch-all segment for failure output when flagr_general_segment rejects it.
flagr_catch_all_summary() {
  printf '%s' "$1" | jq -r '
    [.segments[]? | select((.constraints // []) | length == 0)] |
    if length == 0 then "no unconstrained general segment"
    elif length > 1 then "\(length) unconstrained segments"
    else "general rollout \(.[0].rolloutPercent)%" end'
}
