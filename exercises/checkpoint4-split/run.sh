#!/bin/sh
# Run the Checkpoint 4 split exercise inside the workshop's locked Go image,
# so learners do not need Go on the host. Extra arguments go to the program
# (for example: ./exercises/checkpoint4-split/run.sh -n 200).
set -eu

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo=$(CDPATH= cd -- "$dir/../.." && pwd)
. "$repo/scripts/lib/workshop-env.sh"
image=golang:1.26.8-alpine@sha256:8ac98ca534ac3f51e1f420a1dd2c15e74c75cfa0f23f3ad27eb5d7236c349a0c
network="$(cd "$repo" && workshop_project_name)_private"

docker network inspect "$network" >/dev/null 2>&1 || {
  printf '%s\n' "checkpoint4-split: network $network not found; run ./scripts/init.sh (or docker compose up -d) first." >&2
  exit 1
}

tty=
[ -t 1 ] && tty=-t

# The private network is internal (no internet); the program uses only the
# Go standard library, so nothing needs to be downloaded.
exec docker run --rm $tty \
  --network "$network" \
  -e FLAGR_URL=http://flagr:18000 \
  -e GOTOOLCHAIN=local \
  -e GOCACHE=/tmp/go-cache \
  -e NO_COLOR="${NO_COLOR:-}" \
  -v "$dir:/src:ro" -w /src \
  "$image" go run . "$@"
