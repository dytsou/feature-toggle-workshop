#!/bin/sh

state_file=${VERIFY_STATE_FILE:-state/verifier.json}

state_init() {
  mkdir -p "$(dirname "$state_file")"
  [ -f "$state_file" ] || printf '{"core":{},"bonus":{}}\n' > "$state_file"
}

state_record_core() {
  state_init
  tmp="$state_file.tmp"
  if command -v jq >/dev/null 2>&1; then
    jq --arg checkpoint "$1" '.core[$checkpoint] = "pass"' "$state_file" > "$tmp"
    mv "$tmp" "$state_file"
  else
    printf '{"core":{"%s":"pass"},"bonus":{}}\n' "$1" > "$state_file"
  fi
}

state_record_bonus() {
  state_init
  tmp="$state_file.tmp"
  if command -v jq >/dev/null 2>&1; then
    jq --arg checkpoint "$1" --arg name "$2" --arg status "$3" '.bonus[$checkpoint][$name] = $status' "$state_file" > "$tmp"
    mv "$tmp" "$state_file"
  fi
}

# Record an intermediate result such as 5A, 5B, or 6A. This is not a core pass.
state_record_phase() {
  state_init
  tmp="$state_file.tmp"
  jq --arg checkpoint "$1" --arg phase "$2" --arg status "$3" \
    '.phases[$checkpoint][$phase] = $status' "$state_file" > "$tmp"
  mv "$tmp" "$state_file"
}
