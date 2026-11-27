#!/bin/sh
# Run the Checkpoint 4 split exercise inside the workshop's locked uv image,
# so learners do not need Python on the host. Extra arguments go to the program
# (for example: ./exercises/checkpoint4-split-py/run.sh -n 200).
set -eu

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo=$(CDPATH= cd -- "$dir/../.." && pwd)
. "$repo/scripts/lib/workshop-env.sh"
image=ghcr.io/astral-sh/uv:python3.13-bookworm-slim@sha256:531f855bda2c73cd6ef67d56b733b357cea384185b3022bd09f05e002cd144ca
network="$(cd "$repo" && workshop_project_name)_private"

docker network inspect "$network" >/dev/null 2>&1 || {
  printf '%s\n' "checkpoint4-split-py: network $network not found; run ./scripts/init.sh (or docker compose up -d) first." >&2
  exit 1
}

tty=
[ -t 1 ] && tty=-t

# The private network is internal (no internet). The program uses only the
# Python standard library, and uv is told not to download an interpreter.
exec docker run --rm $tty \
  --network "$network" \
  -e FLAGR_URL=http://flagr:18000 \
  -e NO_COLOR="${NO_COLOR:-}" \
  -e UV_PYTHON_DOWNLOADS=never \
  -e HOME=/tmp \
  -v "$dir:/src:ro" -w /src \
  "$image" uv run --no-project --offline python main.py "$@"
