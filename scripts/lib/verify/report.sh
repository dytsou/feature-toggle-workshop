#!/bin/sh

report_redact() {
  printf '%s' "$1" | sed -E 's/(Authorization|Cookie|Set-Cookie|X-[A-Za-z-]*Token):[^[:space:]]*/\1:[REDACTED]/Ig; s#(https?://[^[:space:]]*([?&](token|key|secret|password)=[^&[:space:]]+)[^[:space:]]*)#[REDACTED-URL]#Ig' | cut -c1-4000
}

report_failure() {
  expected=$1
  actual=$2
  category=$3
  evidence=$4
  hint=$5
  printf '%s\n' '--- verification failure ---' >&2
  printf 'expected: %s\nactual: %s\ncategory: %s\nerror: %s\nhint: %s\n' "$expected" "$actual" "$category" "$(report_redact "$evidence")" "$hint" >&2
}

report_ai_context() {
  printf 'checkpoint=%s category=%s expected=%s actual=%s\n' "${VERIFY_CHECKPOINT:-unknown}" "$1" "$2" "$3" >&2
}
