#!/bin/sh
# Run predict.py inside the workshop's locked uv image,
# so learners do not need Python on the host.
# Usage: ./exercises/checkpoint4-predict/predict.sh [extra args for predict.py]
set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
image=ghcr.io/astral-sh/uv:python3.13-bookworm-slim@sha256:531f855bda2c73cd6ef67d56b733b357cea384185b3022bd09f05e002cd144ca

[ -f "$repo/exercises/checkpoint4-predict/predict.py" ] || {
  printf '%s\n' "predict: predict.py not found in exercises/checkpoint4-predict/; create it first." >&2
  exit 1
}

tty=
[ -t 1 ] && tty=-t

# No network: predict.py only does math with the Python standard library.
exec docker run --rm $tty \
  --network none \
  -e NO_COLOR="${NO_COLOR:-}" \
  -e UV_PYTHON_DOWNLOADS=never \
  -e HOME=/tmp \
  -v "$repo:/src:ro" -w /src \
  "$image" uv run --no-project --offline python exercises/checkpoint4-predict/predict.py "$@"