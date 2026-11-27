#!/bin/sh
# Let an earlier checkpoint's verifier recognize that the learner has moved on.
# Only a complete, valid configuration of a later checkpoint counts; anything else
# (wrong constraint, wrong order, extra catch-all, odd weights) returns no stage
# and the verifier runs its normal checks, so genuine mistakes still fail.

# Classify an OpenFlagr flag-list response (the ?key=...&preload=true array).
# Prints checkpoint3, checkpoint4, checkpoint5:canary, checkpoint5:control, or
# checkpoint6:release; prints nothing otherwise. checkpoint6:release is the
# Checkpoint 6A shape (flag Live, SRE and Beta before general, every segment
# 100% health_center). It is not a core pass.
workshop_stage_from_config() {
  printf '%s' "$1" | jq -r '
    def weight($key): ([.distributions[]? | select(.variantKey == $key) | (.percent | tonumber)] | add) // 0;
    def catch_all: ((.constraints // []) | length) == 0;
    def targets($team): (.constraints // []) as $c |
      ($c | length) == 1 and $c[0].property == "team" and $c[0].operator == "EQ" and
      $c[0].value == ("\"" + $team + "\"") and (.rolloutPercent | tonumber) == 100 and
      weight("health_center") == 100;
    if type != "array" or length != 1 then empty else .[0] |
      ([.segments[]?] | sort_by(.rank, .id)) as $segments |
      ($segments | length) as $n |
      if $n != 3 or ($segments[$n - 1] | catch_all | not) or
         ($segments[$n - 1].rolloutPercent | tonumber) != 100 or
         ([$segments[0:2][] | select(targets("sre"))] | length) != 1 or
         ([$segments[0:2][] | select(targets("beta"))] | length) != 1
      then empty else
        ($segments[$n - 1] | [weight("control"), weight("health_center")]) as $w |
        (($w == [90, 10]) or ($w == [50, 50])) as $canary |
        if .enabled == false then
          if $canary then "checkpoint5:canary" elif $w == [100, 0] then "checkpoint5:control" else empty end
        elif $w == [100, 0] then "checkpoint3"
        elif $canary then "checkpoint4"
        elif $w == [0, 100] then "checkpoint6:release"
        else empty end
      end
    end'
}

workshop_state_has() {
  [ -f "${state_file:-state/verifier.json}" ] &&
    jq -e "$1" "${state_file:-state/verifier.json}" >/dev/null 2>&1
}

# Given the checkpoint being verified and the current stage, print the later checkpoint
# whose verifier should be run instead, or fail when the stage is not later.
workshop_past_target() {
  checkpoint=$1
  stage=$2
  case "$checkpoint/$stage" in
    1/checkpoint3) printf '3\n' ;;
    1/checkpoint4|3/checkpoint4) printf '4\n' ;;
    1/checkpoint5:*|2/checkpoint5:*|3/checkpoint5:*|4/checkpoint5:canary) printf '5\n' ;;
    4/checkpoint5:control) workshop_state_has '.core["4"] == "pass"' && printf '5\n' ;;
    [1-5]/checkpoint6) printf '6\n' ;;
    # Everyone on health_center is also what a too-early general release looks like.
    # Only a recorded 6A phase means the learner has moved on to Checkpoint 6.
    [1-5]/checkpoint6:release) workshop_state_has '.phases["6"]["6A"] == "pass"' && printf '6\n' ;;
    # Live + general 100% control looks like a finished Checkpoint 3.
    # Bonus 5.1 and Checkpoint 5A are the same shape; only recorded progress tells them apart.
    4/checkpoint3)
      if workshop_state_has '.core["5"] == "pass" or .bonus["5"]["5.1"] == "pass"'; then
        printf '5\n'
      elif workshop_state_has '.core["4"] == "pass" and .phases["5"]["5A"] == "pass"'; then
        printf '5\n'
      fi
      ;;
    5/checkpoint3) workshop_state_has '.bonus["5"]["5.1"] == "pass"' && printf '5\n' ;;
    *) return 1 ;;
  esac
}

workshop_stage_description() {
  case "$1" in
    checkpoint3) printf 'SRE and Beta targeted before general, general 100%% control' ;;
    checkpoint4) printf 'Checkpoint 4 canary on the general segment' ;;
    checkpoint5:*) printf 'Checkpoint 5 kill switch (flag Off, targeting intact)' ;;
    checkpoint6) printf 'Checkpoint 6 final architecture (flag deleted, Gate removed)' ;;
    checkpoint6:release) printf 'Checkpoint 6A (flag Live, every segment 100%% health_center)' ;;
  esac
}

workshop_current_stage() {
  stage_config=$(curl --fail --silent --show-error \
    --connect-timeout "${VERIFY_CONNECT_TIMEOUT_SECONDS:-2}" \
    --max-time "${VERIFY_REQUEST_TIMEOUT_SECONDS:-5}" \
    "$(workshop_flagr_url)/api/v1/flags?key=service_health_center&preload=true" 2>/dev/null) || return 1
  if [ "$(printf '%s' "$stage_config" | jq 'length' 2>/dev/null)" = 0 ]; then
    services=$(docker compose config --services 2>/dev/null) || return 0
    printf '%s\n' "$services" | grep -qx gate || printf 'checkpoint6\n'
    return 0
  fi
  workshop_stage_from_config "$stage_config"
}

# Exit 0 with an explanation when the workspace is already at a later checkpoint.
report_if_past_checkpoint() {
  stage=$(workshop_current_stage) || return 0
  [ -n "$stage" ] || return 0
  target=$(workshop_past_target "$VERIFY_CHECKPOINT" "$stage") || return 0
  [ -n "$target" ] || return 0
  next="./scripts/verify/checkpoint-$target.sh"
  description=$(workshop_stage_description "$stage")
  if [ "$stage" = checkpoint3 ] && [ "$target" = 5 ]; then
    if workshop_state_has '.core["5"] == "pass" or .bonus["5"]["5.1"] == "pass"'; then
      next="$next --bonus 5.1"
      description="Bonus 5.1 rollback ($description)"
    else
      description='Checkpoint 5A (general 100% control, flag still Live)'
    fi
  fi
  printf 'CHECKPOINT %s ALREADY PASSED\n' "$VERIFY_CHECKPOINT"
  printf 'Current setup: %s. It builds on Checkpoint %s, so this check is skipped.\n' \
    "$description" "$VERIFY_CHECKPOINT"
  printf 'Next: run %s for the checkpoint you are on.\n' "$next"
  exit 0
}

# Bonus 5.1 is optional during Checkpoint 5. Once the stack is Checkpoint 6A
# or the final architecture, skip it so make verify can pass. This does not
# record a bonus result.
report_if_past_bonus() {
  stage=$(workshop_current_stage) || return 1
  [ -n "$stage" ] || return 1
  target=$(workshop_past_target "${VERIFY_CHECKPOINT:-5}" "$stage") || return 1
  [ "$target" = 6 ] || return 1
  description=$(workshop_stage_description "$stage")
  printf 'BONUS 5.1 ALREADY PASSED\n'
  printf 'Current setup: %s. It is past Bonus 5.1, so this check is skipped.\n' "$description"
  printf 'Next: run ./scripts/verify/checkpoint-6.sh for the checkpoint you are on.\n'
}
