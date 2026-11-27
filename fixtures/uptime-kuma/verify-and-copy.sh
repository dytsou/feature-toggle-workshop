#!/bin/sh
set -eu

target=/target
marker="$target/.workshop-seed-complete"
if [ -f "$marker" ]; then
  exit 0
fi

if [ -n "$(find "$target" -mindepth 1 -maxdepth 1 -print -quit)" ]; then
  printf '%s\n' 'kuma seed target is non-empty without a completion marker' >&2
  exit 1
fi

test -s /seed/README.md
test -s /seed/SHA256SUMS

if ! grep -Eq '^[[:xdigit:]]{64}[[:space:]]+' /seed/SHA256SUMS; then
  printf '%s\n' 'kuma seed checksum manifest has no verifiable entries' >&2
  exit 1
fi
(cd /seed && sha256sum -c SHA256SUMS)

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT INT TERM
cp -R /seed/data/. "$staging/"
touch "$staging/.workshop-seed-complete"
cp -R "$staging/." "$target/"
