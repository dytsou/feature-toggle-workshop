#!/bin/sh
# Start the workshop stack. FastAPI is the default Gate.
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_dir"

usage() {
  printf 'usage: %s [fastapi|go]\n' "$0" >&2
  printf '%s\n' \
    'Start the workshop stack and replace the Gate container.' \
    '  (no argument)  FastAPI Gate' \
    '  fastapi        FastAPI Gate' \
    '  go             Go Gate' >&2
}

[ "$#" -le 1 ] || { usage; exit 2; }
case "${1:-}" in
  '') export WORKSHOP_IMPL=${WORKSHOP_IMPL:-fastapi} ;;
  fastapi|go) export WORKSHOP_IMPL=$1 ;;
  -h|--help) usage; exit 0 ;;
  *) usage; exit 2 ;;
esac

exec ./scripts/init.sh
