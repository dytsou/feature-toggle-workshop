#!/bin/sh
set -eu

repo_dir=${VERIFY_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)}
. "$repo_dir/scripts/lib/verify/gate-source.sh"
surface=${CLEANUP_SURFACE:-$repo_dir/scripts/verify/cleanup-surface.txt}
test -s "$surface"
paths=$(sed -e '/^#/d' -e '/^$/d' "$surface")
for path in $paths; do
  case "$path" in *..*|/*) printf 'invalid cleanup path: %s\n' "$path" >&2; exit 2 ;; esac
  test -f "$repo_dir/$path"
done
if grep -Eiq 'forwardauth|service_health_center|feature-gate|flagr_url' $(printf '%s\n' "$paths" | sed "s#^#$repo_dir/#"); then
  printf '%s\n' 'cleanup surface still contains release dependencies' >&2
  exit 1
fi
source_left=$(gate_source_remaining "$repo_dir")
if [ -n "$source_left" ]; then
  printf 'expected: Gate source removed (app/ and app-go/)\nactual: %s still exists\ncategory: cleanup\nerror: Gate source directories\nhint: The Gate source is still on disk. From the repository root run git rm -r -f app app-go && rm -rf app app-go. That deletes the FastAPI Gate in app/ and the Go Gate in app-go/, including their Dockerfiles. Leave fixtures/starter in place. Then rerun ./scripts/doctor.sh --cleanup.\n' "$source_left" >&2
  exit 1
fi
printf 'cleanup: direct architecture surface passed\n'
