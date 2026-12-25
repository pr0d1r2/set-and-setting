#!/usr/bin/env bats

setup() {
    TMP="$(mktemp -d)"
    SCRIPT="$BATS_TEST_DIRNAME/../../lib/fragment-lint-logicless.sh"
}

teardown() { rm -rf "$TMP"; }

@test "plain bash invocations pass" {
    printf '%s\n' 'pre-commit:' '  commands:' '    shellcheck:' '      run: bash scripts/x.sh {staged_files}' '      timeout: 30s' >"$TMP/clean.yml"
    run bash "$SCRIPT" "$TMP/clean.yml"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "a {staged_files} placeholder is not mistaken for an expression" {
    printf '%s\n' 'pre-commit:' '  commands:' '    lint:' '      run: lefthook-ledger-ids {staged_files}' '      timeout: 30s' >"$TMP/placeholder.yml"
    run bash "$SCRIPT" "$TMP/placeholder.yml"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "a glob brace list in a run value is not mistaken for logic" {
    printf '%s\n' 'pre-commit:' '  commands:' '    lint:' "      run: lefthook-namespace-limit {flake/apps/**/*.nix,justfile}" '      timeout: 30s' >"$TMP/braces.yml"
    run bash "$SCRIPT" "$TMP/braces.yml"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "the logicless skill anti-pattern is a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    nix-flake-check:' '      run: timeout "${LEFTHOOK_NIX_FLAKE_CHECK_TIMEOUT:-$(if [ "$(uname -s)" = "Darwin" ]; then echo 120; else echo 60; fi)}" nix flake check' '      timeout: 600s' >"$TMP/anti.yml"
    run bash "$SCRIPT" "$TMP/anti.yml"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TMP/anti.yml:4: run value embeds"* ]]
}

@test "a conditional in a run value is a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    guarded:' '      run: >' '        if command -v tool >/dev/null 2>&1; then tool;' '        else echo skipped; fi' '      timeout: 30s' >"$TMP/conditional.yml"
    run bash "$SCRIPT" "$TMP/conditional.yml"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TMP/conditional.yml:4: run value embeds a conditional"* ]]
}

@test "a subshell in a run value is a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    grouped:' '      run: (cd app && make lint)' '      timeout: 30s' >"$TMP/subshell.yml"
    run bash "$SCRIPT" "$TMP/subshell.yml"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TMP/subshell.yml:4: run value embeds a subshell"* ]]
}

@test "a logical operator chain in a run value is a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    chained:' '      run: tool one || tool two' '      timeout: 30s' >"$TMP/chain.yml"
    run bash "$SCRIPT" "$TMP/chain.yml"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TMP/chain.yml:4: run value embeds a logical operator chain"* ]]
}

@test "a plain parameter expansion is not a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    expanded:' '      run: lefthook-commit-msg-lint ${1}' '      timeout: 30s' >"$TMP/expansion.yml"
    run bash "$SCRIPT" "$TMP/expansion.yml"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "a default-value expression in a run value is a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    wrapped:' '      run: timeout ${LEFTHOOK_LINT_TIMEOUT:-30} tool' '      timeout: 30s' >"$TMP/default.yml"
    run bash "$SCRIPT" "$TMP/default.yml"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TMP/default.yml:4: run value embeds a default-value expression"* ]]
}

@test "a bare-hyphen default-value expression in a run value is a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    wrapped:' '      run: tool ${LEFTHOOK_LINT_TIMEOUT-30}' '      timeout: 30s' >"$TMP/bare-default.yml"
    run bash "$SCRIPT" "$TMP/bare-default.yml"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TMP/bare-default.yml:4: run value embeds a default-value expression"* ]]
}

@test "a command substitution in a run value is a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    counted:' '      run: tool $(uname -s)' '      timeout: 30s' >"$TMP/cmdsub.yml"
    run bash "$SCRIPT" "$TMP/cmdsub.yml"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TMP/cmdsub.yml:4: run value embeds command substitution"* ]]
}

@test "a command substitution nested in a parameter expansion is a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    indexed:' '      run: tool ${items[$(printf 0)]}' '      timeout: 30s' >"$TMP/nested.yml"
    run bash "$SCRIPT" "$TMP/nested.yml"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TMP/nested.yml:4: run value embeds command substitution"* ]]
}

@test "a backtick nested in a parameter expansion is a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    indexed:' '      run: tool ${items[`printf 0`]}' '      timeout: 30s' >"$TMP/backtick.yml"
    run bash "$SCRIPT" "$TMP/backtick.yml"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TMP/backtick.yml:4: run value embeds command substitution"* ]]
}

@test "a trailing comment after a clean run value is not a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    noted:' '      run: tool # runs the whole tree' '      timeout: 30s' >"$TMP/comment.yml"
    run bash "$SCRIPT" "$TMP/comment.yml"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "logic in a run comment is not a finding" {
    printf '%s\n' 'pre-commit:' '  commands:' '    noted:' '      run: tool # if this were logic it would still be a comment' '      timeout: 30s' >"$TMP/logic-comment.yml"
    run bash "$SCRIPT" "$TMP/logic-comment.yml"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "single-quoted text is not logic" {
    printf '%s\n' 'pre-commit:' '  commands:' '    literal:' "      run: grep '\$(not a substitution|if)' tree" '      timeout: 30s' >"$TMP/quoted.yml"
    run bash "$SCRIPT" "$TMP/quoted.yml"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "a block scalar run value is scanned" {
    printf '%s\n' 'pre-commit:' '  commands:' '    blocked:' '      run: |' '        if [ -f x ]; then' '          tool' '        fi' '      timeout: 30s' >"$TMP/block.yml"
    run bash "$SCRIPT" "$TMP/block.yml"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TMP/block.yml:4: run value embeds a conditional"* ]]
}

@test "each finding names its file and line" {
    printf '%s\n' 'pre-commit:' '  commands:' '    first:' '      run: tool $(uname)' '      timeout: 30s' '    second:' '      run: tool $(uname)' '      timeout: 30s' >"$TMP/two.yml"
    run bash "$SCRIPT" "$TMP/two.yml"
    [ "$status" -eq 1 ]
    [ "${#lines[@]}" -eq 2 ]
    [[ "${lines[0]}" == "$TMP/two.yml:4: "* ]]
    [[ "${lines[1]}" == "$TMP/two.yml:7: "* ]]
}
