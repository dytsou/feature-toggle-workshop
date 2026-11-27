#!/bin/sh

if ! command -v workshop_project_name >/dev/null 2>&1; then
  if [ -n "${VERIFY_ROOT:-}" ] && [ -f "${VERIFY_ROOT}/scripts/lib/workshop-env.sh" ]; then
    . "${VERIFY_ROOT}/scripts/lib/workshop-env.sh"
  elif [ -f scripts/lib/workshop-env.sh ]; then
    . ./scripts/lib/workshop-env.sh
  fi
fi

compose() { docker compose "$@"; }

# Same probe as scripts/doctor.sh. Stopped, starting, and failing healthchecks
# are all not healthy; only a running healthcheck success returns true.
kuma_healthy() {
  compose exec -T kuma extra/healthcheck >/dev/null 2>&1
}

# Run a compose lifecycle command without its per-container progress lines.
# The captured output is shown only when the command fails.
compose_quiet() {
  compose_output=$(mktemp)
  if compose "$@" > "$compose_output" 2>&1; then
    rm -f "$compose_output"
    return 0
  fi
  cat "$compose_output" >&2
  rm -f "$compose_output"
  return 1
}

restore_stopped_service() {
  [ -n "${restore_service:-}" ] || return 0
  service_to_restore=$restore_service
  restore_service=""
  printf 'Restoring %s after the simulated outage...\n' "$service_to_restore"
  if ! compose_quiet start "$service_to_restore"; then
    printf 'verifier: could not restore %s; run docker compose start %s and check service readiness before retrying.\n' "$service_to_restore" "$service_to_restore" >&2
    return 1
  fi
}

restore_on_exit() {
  verifier_exit_status=$1
  trap - EXIT
  if ! restore_stopped_service; then
    [ "$verifier_exit_status" -ne 0 ] || verifier_exit_status=1
  fi
  exit "$verifier_exit_status"
}

stop_temporarily() {
  service=$1
  restore_service=$service
  trap 'restore_on_exit "$?"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  printf 'Simulating outage: stopping %s...\n' "$service"
  compose_quiet stop "$service"
}

assert_service_absent() {
  if compose config --services | grep -qx "$1"; then
    report_failure "service $1 absent" "service $1 present" cleanup compose "Remove the retired service from the active Compose file."
    return 1
  fi
  project=$(workshop_project_name)
  if docker ps --all --filter "label=com.docker.compose.project=$project" \
    --filter "label=com.docker.compose.service=$1" --format '{{.ID}}' | grep -q .; then
    report_failure "no $1 container" "orphan $1 remains" cleanup compose "Run docker compose up -d --remove-orphans."
    return 1
  fi
}
