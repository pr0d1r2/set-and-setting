#!/usr/bin/env bats

# Unit tests for the wrapper the set fragment calls instead of carrying the
# skip-when-absent conditional inline. Contract: `rekall check` runs when
# rekall is on PATH, its exit status propagates, and an absent rekall is a
# quiet skip.

setup() {
    TMP="$(mktemp -d)"
    mkdir -p "$TMP/bin"
    SCRIPT="$BATS_TEST_DIRNAME/../../lib/rekall-check.sh"
}

teardown() { rm -rf "$TMP"; }

@test "rekall on PATH is invoked" {
    printf '#!/usr/bin/env bash\necho rekall ran\n' >"$TMP/bin/rekall"
    chmod +x "$TMP/bin/rekall"
    run env PATH="$TMP/bin:$PATH" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$output" = "rekall ran" ]
}

@test "rekall's failure propagates" {
    printf '#!/usr/bin/env bash\nexit 1\n' >"$TMP/bin/rekall"
    chmod +x "$TMP/bin/rekall"
    run env PATH="$TMP/bin:$PATH" bash "$SCRIPT"
    [ "$status" -eq 1 ]
}

@test "an absent rekall is a quiet skip" {
    ln -s "$(command -v bash)" "$TMP/bin/bash"
    run env PATH="$TMP/bin" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$output" = "lefthook SKIPPED rekall check -- not on PATH" ]
}
