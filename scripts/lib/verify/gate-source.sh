#!/bin/sh

# Directories that exist only to implement the Gate. fixtures/starter copies
# stay so reset --restore-source can bring the Gate back for earlier checkpoints.
# A directory counts as removed when no git-tracked files remain under it.
# Untracked and ignored leftovers (.venv, .pytest_cache, .ruff_cache) do not
# keep the Gate source present.
gate_source_dirs='app app-go'

gate_source_tracked() {
  root=$1
  path=$2
  git -C "$root" ls-files -- "$path" 2>/dev/null | grep -q .
}

# Print the directories that still contain git-tracked files, relative to root.
gate_source_remaining() {
  root=${1:-.}
  remaining=
  for path in $gate_source_dirs; do
    if gate_source_tracked "$root" "$path"; then
      if [ -n "$remaining" ]; then
        remaining="$remaining and $path/"
      else
        remaining="$path/"
      fi
    fi
  done
  printf '%s' "$remaining"
}
