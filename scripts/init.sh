#!/bin/sh
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_dir"

usage() {
  printf 'usage: %s [fastapi|go]\n' "$0" >&2
  printf '%s\n' 'FastAPI is the default Gate. Pass go to start the Go Gate.' >&2
}

[ "$#" -le 1 ] || { usage; exit 2; }
case "${1:-}" in
  ''|fastapi|go) ;;
  *) usage; exit 2 ;;
esac
. "$repo_dir/scripts/lib/workshop-env.sh"

case "${1:-${WORKSHOP_IMPL:-fastapi}}" in
  fastapi) export GATE_CONTEXT=./app ;;
  go) export GATE_CONTEXT=./app-go ;;
  *) usage; exit 2 ;;
esac

for tool in docker curl jq; do
  command -v "$tool" >/dev/null 2>&1 || {
    printf 'init: missing %s; see docs/learner-guide.md prerequisites\n' "$tool" >&2
    exit 1
  }
done
docker info >/dev/null 2>&1 || {
  printf '%s\n' 'init: start Docker Desktop or OrbStack, then retry' >&2
  exit 1
}
docker compose config -q

# OrbStack/Docker can start Traefik even when another program already owns the
# loopback port; the stack then looks healthy but every URL fails. Check first.
if [ -z "$(docker compose ps --status running --quiet traefik 2>/dev/null)" ]; then
  port_status=0
  host_port=$(workshop_port)
  curl --silent --output /dev/null --connect-timeout 1 --max-time 2 "http://127.0.0.1:${host_port}/" || port_status=$?
  [ "$port_status" -eq 7 ] || {
    printf '%s\n' "init: 127.0.0.1:${host_port} is already used by another program." \
      "init: find it with: lsof -nP -iTCP:${host_port} -sTCP:LISTEN" \
      'init: stop that program, then rerun ./scripts/init.sh' >&2
    exit 1
  }
fi

if [ ! -d "$GATE_CONTEXT" ]; then
  printf '%s\n' "init: Gate source $GATE_CONTEXT is missing." \
    'init: Checkpoint 6 removes app/ and app-go/. Run ./scripts/reset.sh --restore-source to return to Checkpoint 0.' >&2
  exit 1
fi

# First host-side uv/go use needs a network. Do it here when the tools are
# already installed so the provided flag helper does not discover that later.
# Missing tools are fine: the Gate container does not need them.
if [ -f "$repo_dir/app/pyproject.toml" ] && command -v uv >/dev/null 2>&1; then
  printf '%s\n' 'init: uv sync --directory app'
  uv sync --directory "$repo_dir/app" ||
    printf '%s\n' 'init: uv sync failed. The flag helper needs a network the first time. The Gate container can still start.' >&2
fi
if [ -f "$repo_dir/app-go/go.mod" ] && command -v go >/dev/null 2>&1; then
  printf '%s\n' 'init: go mod download -C app-go'
  go mod download -C "$repo_dir/app-go" ||
    printf '%s\n' 'init: go mod download failed. The flag helper needs a network the first time. The Gate container can still start.' >&2
fi

if [ "${WORKSHOP_SKIP_IMAGE_LOCK:-0}" != "1" ]; then
  ./scripts/lib/verify/image-lock.sh
fi

docker compose run --rm kuma-seed
docker compose up -d --build traefik flagr kuma gate
# Replace the Gate container so switching FastAPI and Go does not keep the previous image.
docker compose up -d --force-recreate --no-deps gate
./scripts/doctor.sh
