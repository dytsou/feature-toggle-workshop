#!/bin/sh

parse_bonus_args() {
  BONUS_REQUESTED=0
  BONUS_NAMES=""
  [ "$#" -eq 0 ] && return 0
  bonus_usage='usage: ./scripts/verify/checkpoint-N.sh (Checkpoint 5 also accepts: --bonus 5.1)'
  [ "$1" = "--bonus" ] || { printf '%s\n' "$bonus_usage" >&2; return 2; }
  shift
  [ "$#" -gt 0 ] || { printf '%s\n' "$bonus_usage" >&2; return 2; }
  BONUS_REQUESTED=1
  for bonus in "$@"; do
    case "$bonus" in
      5.1)
        [ "${VERIFY_CHECKPOINT:-}" = 5 ] || {
          printf 'Bonus 5.1 belongs to Checkpoint 5; run ./scripts/verify/checkpoint-5.sh --bonus 5.1\n' >&2
          return 2
        }
        BONUS_NAMES="$BONUS_NAMES $bonus" ;;
      *) printf 'unsupported bonus selector: %s\n' "$bonus" >&2; return 2 ;;
    esac
  done
}

run_requested_bonuses() {
  [ "${BONUS_REQUESTED:-0}" -eq 1 ] || return 0
  if report_if_past_bonus; then
    return 0
  fi
  for bonus in $BONUS_NAMES; do
    "${VERIFY_ROOT}/scripts/lib/verify/bonus-checkpoint-5.sh" "$bonus" || {
      printf 'bonus %s failed; core state is unchanged\n' "$bonus" >&2
      state_record_bonus "$VERIFY_CHECKPOINT" "$bonus" fail
      return 1
    }
    state_record_bonus "$VERIFY_CHECKPOINT" "$bonus" pass
  done
}
