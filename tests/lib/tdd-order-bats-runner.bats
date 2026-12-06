#!/usr/bin/env bats

# Unit tests for the runner the bats fragment calls instead of computing the
# spec dir inline. Contract: tests/unit/ is the spec dir when it tracks .bats
# files, tests otherwise, and LEFTHOOK_TDD_SPEC_DIR overrides both.

load ../git-env

setup() {
    TMP="$(mktemp -d)"
    mkdir -p "$TMP/bin"
    printf '#!/usr/bin/env bash\necho "SPEC_DIR=$LEFTHOOK_TDD_SPEC_DIR"\n' >"$TMP/bin/lefthook-tdd-order-bats"
    chmod +x "$TMP/bin/lefthook-tdd-order-bats"
    SCRIPT="$BATS_TEST_DIRNAME/../../lib/tdd-order-bats-runner.sh"
    git init -q "$TMP"
    git -C "$TMP" config user.email t@example.com
    git -C "$TMP" config user.name t
}

teardown() { rm -rf "$TMP"; }

run_in_worktree() {
    run env PATH="$TMP/bin:$PATH" bash -c "cd '$TMP' && bash '$SCRIPT'"
}

@test "a tracked tests/unit spec selects tests/unit" {
    mkdir -p "$TMP/tests/unit"
    printf '@test "x" { true; }\n' >"$TMP/tests/unit/a.bats"
    git -C "$TMP" add -A
    run_in_worktree
    [ "$status" -eq 0 ]
    [ "$output" = "SPEC_DIR=tests/unit" ]
}

@test "a tracked top-level spec selects tests" {
    mkdir -p "$TMP/tests"
    printf '@test "x" { true; }\n' >"$TMP/tests/a.bats"
    git -C "$TMP" add -A
    run_in_worktree
    [ "$status" -eq 0 ]
    [ "$output" = "SPEC_DIR=tests" ]
}

@test "an untracked tests/unit spec still selects tests" {
    mkdir -p "$TMP/tests/unit"
    printf '@test "x" { true; }\n' >"$TMP/tests/unit/a.bats"
    run_in_worktree
    [ "$status" -eq 0 ]
    [ "$output" = "SPEC_DIR=tests" ]
}

@test "LEFTHOOK_TDD_SPEC_DIR overrides the computed default" {
    mkdir -p "$TMP/tests/unit"
    printf '@test "x" { true; }\n' >"$TMP/tests/unit/a.bats"
    git -C "$TMP" add -A
    run env PATH="$TMP/bin:$PATH" LEFTHOOK_TDD_SPEC_DIR=custom \
        bash -c "cd '$TMP' && bash '$SCRIPT'"
    [ "$status" -eq 0 ]
    [ "$output" = "SPEC_DIR=custom" ]
}
