#!/bin/sh
set -eu

lock=${1:-images.lock}
test -s "$lock"
for image in traefik flagr kuma go_builder alpine_runtime uv_python; do
  grep -q "^  $image:" "$lock"
done
if grep -q 'digest: TBD' "$lock"; then
  printf '%s\n' 'image lock: pending fixture freeze (set WORKSHOP_SKIP_IMAGE_LOCK=1 only for local scaffolding)' >&2
  exit 2
fi
if grep -q 'compatibility_tuple: pending-fixture-freeze' "$lock"; then
  printf '%s\n' 'image lock: Kuma fixture compatibility tuple is not frozen' >&2
  exit 2
fi
