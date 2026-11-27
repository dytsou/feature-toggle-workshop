#!/bin/sh
# Dev reload mirrors the Go Gate: with DEV_RELOAD=1, restart when Python
# sources change. Dependencies come from the image venv; nothing is downloaded.
set -eu

cd /app
export UV_PYTHON_DOWNLOADS=never
export UV_NO_DEV=1
export UV_NO_SYNC=1
export UV_PROJECT_ENVIRONMENT=/app/.venv
export UV_CACHE_DIR=/tmp/uv-cache
export HOME=/tmp
export PYTHONUNBUFFERED=1
export PYTHONSAFEPATH=1

if [ "${DEV_RELOAD:-0}" != 1 ]; then
  PYTHONPATH=/app exec uv run --offline --frozen --no-dev --no-sync python -m feature_gate
fi

fingerprint() {
  find /workspace -type f -name '*.py' -exec sha256sum {} + 2>/dev/null | sort | sha256sum
}

imports() {
  PYTHONPATH=/workspace uv run --offline --frozen --no-dev --no-sync python -c "import feature_gate"
}

imports
PYTHONPATH=/workspace uv run --offline --frozen --no-dev --no-sync python -m feature_gate &
pid=$!
last=$(fingerprint)
trap 'kill "$pid" 2>/dev/null || true' EXIT INT TERM
while kill -0 "$pid" 2>/dev/null; do
  sleep 1
  current=$(fingerprint)
  if [ "$current" != "$last" ]; then
    if ! imports; then
      printf '%s\n' 'Reload failed; the last working Gate is still running.' >&2
      last=$current
      continue
    fi
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    PYTHONPATH=/workspace uv run --offline --frozen --no-dev --no-sync python -m feature_gate &
    pid=$!
    last=$current
  fi
done
