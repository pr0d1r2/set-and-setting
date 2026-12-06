#!/usr/bin/env bash
# Runs `rekall check` for the lefthook set fragment, skipping quietly when
# rekall is not on PATH. Extracted from the fragment so lefthook.yml carries
# no embedded logic (set/skills/lefthook/logicless.md).

set -euo pipefail

if ! command -v rekall >/dev/null 2>&1; then
  echo "lefthook SKIPPED rekall check -- not on PATH"
  exit 0
fi

exec rekall check
