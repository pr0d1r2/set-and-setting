#!/usr/bin/env bash
# Resolves the TDD spec directory and runs tdd-order-bats against it:
# tests/unit/ when that directory tracks .bats files, tests otherwise.
# LEFTHOOK_TDD_SPEC_DIR still overrides the computed default. Extracted from
# the lefthook bats fragment so lefthook.yml carries no embedded logic
# (set/skills/lefthook/logicless.md).

set -euo pipefail

if [ -z "${LEFTHOOK_TDD_SPEC_DIR:-}" ]; then
  if git ls-files -- tests/unit/ | grep -qE '\.bats$'; then
    LEFTHOOK_TDD_SPEC_DIR=tests/unit
  else
    LEFTHOOK_TDD_SPEC_DIR=tests
  fi
fi
export LEFTHOOK_TDD_SPEC_DIR

exec lefthook-tdd-order-bats
