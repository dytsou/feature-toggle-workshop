#!/bin/sh
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_dir"
mode=checkpoint0
case "$#/${1:-}" in
  0/) ;;
  1/--cleanup) mode=cleanup ;;
  *) printf 'usage: %s [--cleanup]\n' "$0" >&2; exit 2 ;;
esac
. "$repo_dir/scripts/lib/workshop-env.sh"

deadline=${WORKSHOP_DOCTOR_DEADLINE_SECONDS:-30}
wait_for() {
  label=$1
  service=$2
  shift 2
  end=$(( $(date +%s) + deadline ))
  while :; do
    if "$@" >/dev/null 2>&1; then return 0; fi
    [ "$(date +%s)" -lt "$end" ] || {
      printf 'doctor: timed out waiting for %s\n' "$label" >&2
      if [ "$service" = traefik ]; then
        host_port=$(workshop_port)
        printf '%s\n' "doctor: nothing answers on $(workshop_health_url); is port ${host_port} used by another program?" \
          "doctor: check with: lsof -nP -iTCP:${host_port} -sTCP:LISTEN" \
          'doctor: after freeing the port run: docker compose restart traefik && ./scripts/doctor.sh' >&2
      else
        printf 'doctor: inspect with: docker compose ps && docker compose logs --tail=30 %s\n' "$service" >&2
      fi
      return 1
    }
    sleep 1
  done
}

gate_ready() { docker compose exec -T gate wget -qO- http://127.0.0.1:8080/health; }
flagr_ready() { docker compose exec -T flagr wget -qO- http://127.0.0.1:18000/api/v1/health; }
kuma_ready() { docker compose exec -T kuma extra/healthcheck; }
public_ready() { curl --fail --silent --show-error --connect-timeout 2 --max-time 5 "$(workshop_health_url)/healthz"; }
dashboard_ready() { curl --fail --silent --show-error --location --connect-timeout 2 --max-time 5 "$(workshop_health_url)/"; }

if [ "$mode" = cleanup ]; then
  ./scripts/lib/verify/cleanup.sh
  wait_for 'direct dashboard' traefik dashboard_ready
  printf 'doctor: cleanup ready\n'
  exit 0
fi

wait_for 'Feature Gate health' gate gate_ready
wait_for 'OpenFlagr health' flagr flagr_ready
wait_for 'Uptime Kuma health' kuma kuma_ready
wait_for 'public health probe' traefik public_ready
printf 'doctor: checkpoint0 ready\n'
