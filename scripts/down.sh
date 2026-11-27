#!/bin/sh
# Stop the workshop stack. The argument selects the Gate source Compose resolves.
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_dir"

usage() {
  printf 'usage: %s [fastapi|go]\n' "$0" >&2
}

[ "$#" -le 1 ] || { usage; exit 2; }
case "${1:-${WORKSHOP_IMPL:-fastapi}}" in
  fastapi) export GATE_CONTEXT=./app ;;
  go) export GATE_CONTEXT=./app-go ;;
  -h|--help) usage; exit 0 ;;
  *) usage; exit 2 ;;
esac

docker compose down --remove-orphans
