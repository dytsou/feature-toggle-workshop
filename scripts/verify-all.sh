#!/bin/sh
# Run Checkpoint 1–5 verifiers and Bonus 5.1 against the stack that is already up.
# This does not change the Gate implementation or the OpenFlagr flag.
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_dir"

usage() {
  printf 'usage: %s [fastapi|go]\n' "$0" >&2
  printf '%s\n' 'Checkpoint 6A is ./scripts/verify/checkpoint-6.sh while the Gate and flag remain. Core is that same command after you remove the Gate by hand, run git rm -r -f app app-go && rm -rf app app-go, and delete the flag. ./scripts/apply-solution.sh 6 is the fallback if you fall behind; it also removes that source.' >&2
}

[ "$#" -le 1 ] || { usage; exit 2; }
case "${1:-${WORKSHOP_IMPL:-fastapi}}" in
  fastapi) export GATE_CONTEXT=./app ;;
  go) export GATE_CONTEXT=./app-go ;;
  -h|--help) usage; exit 0 ;;
  *) usage; exit 2 ;;
esac

./scripts/verify/checkpoint-1.sh
./scripts/verify/checkpoint-2.sh
./scripts/verify/checkpoint-3.sh
./scripts/verify/checkpoint-4.sh
./scripts/verify/checkpoint-5.sh
./scripts/verify/checkpoint-5.sh --bonus 5.1
