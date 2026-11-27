#!/bin/sh
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_dir"
checkpoint=${1:-}
[ "$#" -eq 1 ] || { printf 'usage: ./scripts/apply-solution.sh 1|2|6\n' >&2; exit 2; }

case "$checkpoint" in
  1)
    cp "$repo_dir/app/feature_gate/evaluate.py.ans" "$repo_dir/app/feature_gate/evaluate.py"
    cp "$repo_dir/app-go/evaluate.go.ans" "$repo_dir/app-go/evaluate.go"
    printf 'copied Checkpoint 1 answers over the learner files\n'
    printf 'Wait for the Gate to reload, then run ./scripts/verify/checkpoint-1.sh\n'
    ;;
  2)
    cp "$repo_dir/app/feature_gate/fallback.py.ans" "$repo_dir/app/feature_gate/fallback.py"
    cp "$repo_dir/app-go/fallback.go.ans" "$repo_dir/app-go/fallback.go"
    printf 'copied Checkpoint 2 answers over the learner files\n'
    printf 'Wait for the Gate to reload, then run ./scripts/verify/checkpoint-2.sh\n'
    ;;
  6)
    cp solutions/checkpoint-6/compose.yaml compose.yaml
    cp solutions/checkpoint-6/traefik/traefik.yml traefik/traefik.yml
    cp solutions/checkpoint-6/traefik/dynamic.yml traefik/dynamic.yml
    printf 'Starting the Checkpoint 6 services and removing the Gate container...\n'
    compose_log=$(mktemp)
    docker compose up -d --remove-orphans > "$compose_log" 2>&1 || {
      cat "$compose_log" >&2
      rm -f "$compose_log"
      exit 1
    }
    rm -f "$compose_log"
    printf 'Removing the Gate source...\n'
    git rm -r -f --ignore-unmatch -- app app-go
    rm -rf app app-go
    printf 'applied Checkpoint 6 direct-path solution and removed app/ and app-go/; delete the flag in OpenFlagr, then run ./scripts/verify/checkpoint-6.sh\n'
    ;;
  *)
    printf 'usage: ./scripts/apply-solution.sh 1|2|6\n' >&2
    exit 2
    ;;
esac
