#!/bin/sh
set -eu

binary=/tmp/feature-gate

if [ "${DEV_RELOAD:-0}" != 1 ]; then
	exec /app/gate
fi

fingerprint() {
	find /workspace -type f \( -name '*.go' -o -name 'go.mod' \) -exec sha256sum {} + 2>/dev/null | sort | sha256sum
}

build() {
	(
		cd /workspace
		GOCACHE=/tmp/go-build-cache go build -trimpath -o "$binary.next" .
	)
}

build
mv "$binary.next" "$binary"
"$binary" &
pid=$!
last=$(fingerprint)
trap 'kill "$pid" 2>/dev/null || true' EXIT INT TERM
while kill -0 "$pid" 2>/dev/null; do
  sleep 1
  current=$(fingerprint)
  if [ "$current" != "$last" ]; then
    if ! build; then
      printf '%s\n' 'Reload failed; the last working Gate is still running.' >&2
      last=$current
      continue
    fi
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    mv "$binary.next" "$binary"
    "$binary" &
    pid=$!
    last=$current
  fi
done
