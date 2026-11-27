#!/bin/sh

if ! command -v workshop_health_url >/dev/null 2>&1; then
  if [ -n "${VERIFY_ROOT:-}" ] && [ -f "${VERIFY_ROOT}/scripts/lib/workshop-env.sh" ]; then
    . "${VERIFY_ROOT}/scripts/lib/workshop-env.sh"
  elif [ -f scripts/lib/workshop-env.sh ]; then
    . ./scripts/lib/workshop-env.sh
  fi
fi

http_status() {
  curl --location --connect-timeout "${VERIFY_CONNECT_TIMEOUT_SECONDS:-2}" --max-time "${VERIFY_REQUEST_TIMEOUT_SECONDS:-5}" \
    --silent --show-error --output "${2:-/dev/null}" --write-out '%{http_code}' "$1"
}

poll_until() {
  deadline=${POLL_DEADLINE_SECONDS:-20}
  end=$(( $(date +%s) + deadline ))
  poll_output=$(mktemp)
  while :; do
    if "$@" > "$poll_output" 2>&1; then
      cat "$poll_output"
      rm -f "$poll_output"
      return 0
    fi
    if [ "$(date +%s)" -ge "$end" ]; then
      cat "$poll_output" >&2
      rm -f "$poll_output"
      return 1
    fi
    sleep 1
  done
}

assert_http_status() {
  url=$1
  expected=$2
  actual=$(http_status "$url")
  if [ "$actual" != "$expected" ]; then
    report_failure "HTTP $expected" "HTTP $actual" http "route=$url" "Inspect the current checkpoint configuration."
    return 1
  fi
}

# Follow the same redirects and cookie flow as a browser, including resources
# and the Socket.IO connection. HTML 200 alone does not prove Kuma is usable.
assert_dashboard() {
  identity=$1
  dashboard_tmp=$(mktemp -d)
  base=$(workshop_health_url)
  status=$(curl --location --silent --show-error --connect-timeout 2 --max-time 5 \
    --cookie-jar "$dashboard_tmp/cookies" --cookie "$dashboard_tmp/cookies" \
    --output "$dashboard_tmp/page" --write-out '%{http_code}' "$base/?as=$identity")
  asset=$(sed -n 's/.*<script type="module"[^>]*src="\([^"]*\)".*/\1/p' "$dashboard_tmp/page" | head -n1)
  if [ "$status" != 200 ] || [ -z "$asset" ]; then
    rm -rf "$dashboard_tmp"
    report_failure 'Kuma HTML and module entry' "HTTP $status" dashboard "identity=$identity" 'Check the Gate and Kuma fixture.'
    return 1
  fi
  status=$(curl --silent --show-error --connect-timeout 2 --max-time 5 \
    --cookie "$dashboard_tmp/cookies" --output "$dashboard_tmp/asset" --write-out '%{http_code}' "$base$asset")
  if [ "$status" != 200 ] || grep -q 'Early Access' "$dashboard_tmp/asset"; then
    rm -rf "$dashboard_tmp"
    report_failure 'dashboard JavaScript HTTP 200' "HTTP $status" dashboard "identity=$identity" 'Preserve workshop_identity through ForwardAuth and resource requests.'
    return 1
  fi
  status=$(curl --silent --show-error --connect-timeout 2 --max-time 5 \
    --cookie "$dashboard_tmp/cookies" --output "$dashboard_tmp/socket" --write-out '%{http_code}' "$base/socket.io/?EIO=4&transport=polling")
  if [ "$status" != 200 ] || ! sed 's/^0//' "$dashboard_tmp/socket" | jq -e '.sid | length > 0' >/dev/null 2>&1; then
    rm -rf "$dashboard_tmp"
    report_failure 'Socket.IO handshake' "HTTP $status" dashboard "identity=$identity" 'Check that the browser identity also reaches socket requests.'
    return 1
  fi
  rm -rf "$dashboard_tmp"
}

# The first line of an unfilled Gate exercise, or empty when that checkpoint is filled.
# A missing Gate does not fail here; the checkpoint's own request checks report it.
gate_checkpoint_todo() {
  checkpoint=$1
  body=$(mktemp)
  curl --silent --connect-timeout "${VERIFY_CONNECT_TIMEOUT_SECONDS:-2}" \
    --max-time "${VERIFY_REQUEST_TIMEOUT_SECONDS:-5}" \
    --output "$body" "$(workshop_health_url)/?as=alice" >/dev/null 2>&1 || true
  line=$(grep -F "checkpoint ${checkpoint}: TODO:" "$body" | head -n 1 || true)
  rm -f "$body"
  printf '%s' "$line"
}
