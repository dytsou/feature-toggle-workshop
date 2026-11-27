#!/bin/sh
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_dir"

case "${1:-}" in
  ''|--kuma|--restore-source) ;;
  *) printf 'usage: %s [--kuma|--restore-source]\n' "$0" >&2; exit 2 ;;
esac
[ "$#" -le 1 ] || { printf 'reset: expected at most one option\n' >&2; exit 2; }
. "$repo_dir/scripts/lib/workshop-env.sh"

if [ "${1:-}" != --kuma ] && [ "${1:-}" != --restore-source ]; then
  docker compose config --services | grep -qx gate || {
    printf '%s\n' 'reset: Checkpoint 6 removed Gate; use --restore-source to return to Checkpoint 0' >&2
    exit 2
  }
fi

if [ "${1:-}" = "--kuma" ]; then
  docker compose config -q
  docker compose --project-directory "$repo_dir" -f "$repo_dir/fixtures/starter/compose.yaml" config -q
  docker compose stop kuma >/dev/null
  docker compose rm -sf kuma >/dev/null
  project=$(workshop_project_name)
  kuma_volume=$(docker volume ls --filter "name=^${project}_kuma-data$" --format '{{.Name}}')
  if [ -n "$kuma_volume" ]; then docker volume rm "$kuma_volume" >/dev/null; fi
  docker compose --project-directory "$repo_dir" -f "$repo_dir/fixtures/starter/compose.yaml" run --rm --no-deps kuma-seed
  docker compose up -d kuma
  printf 'reset: Kuma fixture restored\n'
  exit 0
fi

if [ "${1:-}" = --restore-source ]; then
  # Use the known starter architecture even if the learner's Compose is invalid.
  # Check every restore input before deleting runtime data or overwriting source.
  while IFS= read -r path; do
    case "$path" in ''|'#'*) continue ;; esac
    test -f "fixtures/starter/$path"
  done < fixtures/starter/manifest.txt
  docker compose --project-directory "$repo_dir" -f "$repo_dir/fixtures/starter/compose.yaml" down -v --remove-orphans
  while IFS= read -r path; do
    case "$path" in ''|'#'*) continue ;; esac
    source="fixtures/starter/$path"
    test -f "$source"
    mkdir -p "$(dirname "$path")"
    cp "$source" "$path"
  done < fixtures/starter/manifest.txt
else
  docker compose down -v --remove-orphans
fi
rm -f state/verifier.json
./scripts/init.sh
