#!/bin/sh

VERIFY_ROOT=${VERIFY_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)}
export VERIFY_ROOT
. "$VERIFY_ROOT/scripts/lib/workshop-env.sh"
. "$VERIFY_ROOT/scripts/lib/verify/report.sh"
. "$VERIFY_ROOT/scripts/lib/verify/state.sh"
. "$VERIFY_ROOT/scripts/lib/verify/http.sh"
. "$VERIFY_ROOT/scripts/lib/verify/docker.sh"
. "$VERIFY_ROOT/scripts/lib/verify/gate-source.sh"
. "$VERIFY_ROOT/scripts/lib/verify/flagr.sh"
. "$VERIFY_ROOT/scripts/lib/verify/bonus.sh"
. "$VERIFY_ROOT/scripts/lib/verify/progress.sh"

verify_begin() {
  VERIFY_CHECKPOINT=$1
  export VERIFY_CHECKPOINT
  cd "$VERIFY_ROOT"
  for tool in docker curl jq; do
    command -v "$tool" >/dev/null 2>&1 || {
      printf 'verifier: missing %s; see docs/learner-guide.md prerequisites\n' "$tool" >&2
      return 1
    }
  done
}

verify_fail() {
  report_failure "$@"
  report_ai_context "$3" "$1" "$2"
  return 1
}

verify_core_pass() {
  restore_stopped_service || return 1
  state_record_core "$VERIFY_CHECKPOINT"
  printf 'CHECKPOINT %s CORE PASS\n' "$VERIFY_CHECKPOINT"
}
