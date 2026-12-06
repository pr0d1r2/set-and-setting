#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031

# Unit tests for setting/lib/assemble-lefthook.sh -- assembles lefthook.yml
# from integration fragments by merging pre-commit + pre-push sections.
# No remotes: block -- all linters are pinned flake checks (#102 FLIP).

write_commands() {
    printf '\n%s\n' "$1:"
    printf '%s\n' "  commands:" \
        "    $2:" "      glob: \"$3\"" \
        "      run: lefthook-$2 {$4}"
}

setup() {
    load git-env
    bats_require_minimum_version 1.5.0
    FRAGMENTS_DIR="$(mktemp -d)"
    _ORIG_FRAGMENTS_DIR="$FRAGMENTS_DIR"
    export out
    out="$(mktemp -d)"
    SCRIPT="$BATS_TEST_DIRNAME/../setting/lib/assemble-lefthook.sh"

    {
        printf '%s\n' "---"
        write_commands pre-commit gitleaks "*" staged_files
        write_commands pre-commit git-conflict-markers "*" staged_files
        write_commands pre-commit git-no-local-paths "*" staged_files
        printf '%s\n' '    nix-flake-check:' \
            '      glob: "*.nix"' \
            '      run: timeout ${LEFTHOOK_NIX_FLAKE_CHECK_TIMEOUT:-600} nix flake check --option accept-flake-config false'
    } >"$FRAGMENTS_DIR/base.yml"

    printf '%s\n' "---" >"$FRAGMENTS_DIR/nix.yml"
    printf '%s\n' "---" >"$FRAGMENTS_DIR/shell.yml"

    {
        printf '%s\n' "---"
        write_commands pre-commit rubocop "**/*.rb" staged_files
        write_commands pre-push rubocop "**/*.rb" push_files
    } >"$FRAGMENTS_DIR/rubocop.yml"

    {
        printf '%s\n' "---"
        write_commands pre-push rspec "**/*_spec.rb" push_files
    } >"$FRAGMENTS_DIR/rspec.yml"

    {
        printf '%s\n' "---"
        write_commands pre-commit reek "**/*.rb" staged_files
        write_commands pre-push reek "**/*.rb" push_files
    } >"$FRAGMENTS_DIR/reek.yml"

    {
        printf '%s\n' "---"
        write_commands pre-push brakeman "**/*.rb" push_files
    } >"$FRAGMENTS_DIR/brakeman.yml"

    {
        printf '%s\n' "---"
        write_commands pre-commit bundle-audit "Gemfile.lock" staged_files
        write_commands pre-push bundle-audit "Gemfile.lock" push_files
    } >"$FRAGMENTS_DIR/bundle-audit.yml"

    {
        printf '%s\n' "---"
        write_commands pre-commit ascii-check "*.nix" staged_files
        write_commands pre-push ascii-check "*.nix" push_files
    } >"$FRAGMENTS_DIR/ascii.yml"

    {
        printf '%s\n' "---"
        write_commands pre-commit mdlint "*.md" staged_files
        write_commands pre-push mdlint "*.md" push_files
    } >"$FRAGMENTS_DIR/markdown.yml"

    {
        printf '%s\n' "---"
        write_commands pre-commit yamllint "*.yml" staged_files
        write_commands pre-push yamllint "*.yml" push_files
    } >"$FRAGMENTS_DIR/yaml.yml"

    {
        printf '%s\n' "---"
        write_commands pre-commit set-ref-resolution "set/**/*.md" staged_files
        write_commands pre-push set-ref-resolution "set/**/*.md" push_files
    } >"$FRAGMENTS_DIR/set.yml"

    export FRAGMENTS_DIR
}

teardown() {
    rm -rf "$_ORIG_FRAGMENTS_DIR" "$out"
}

@test "produces lefthook.yml" {
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ -f "$out/lefthook.yml" ]
}

@test "output starts with YAML document marker" {
    bash "$SCRIPT"
    head -1 "$out/lefthook.yml" | grep -q '^---$'
}

@test "tracked consumer overrides are extended and merged by lefthook" {
    local workdir
    workdir="$(mktemp -d)"
    git -C "$workdir" init -q
    printf '%s\n' \
        '---' \
        'pre-commit:' \
        '  commands:' \
        '    mdlint:' \
        '      # Broken upstream; see https://example.test/upstream/issues/23.' \
        '      skip: true' >"$workdir/lefthook-overrides.yml"
    cd "$workdir"
    FRAGMENTS="markdown" bash "$SCRIPT"
    cp "$out/lefthook.yml" lefthook.yml

    grep -A1 '^extends:' lefthook.yml | grep -q 'lefthook-overrides.yml'
    run lefthook dump
    [ "$status" -eq 0 ]
    echo "$output" | grep -A3 'mdlint:' | grep -q 'skip: true'
    rm -rf "$workdir"
}

@test "generated config has no dangling override reference" {
    local workdir
    workdir="$(mktemp -d)"
    cd "$workdir"
    bash "$SCRIPT"
    run ! grep -q '^extends:' "$out/lefthook.yml"
    rm -rf "$workdir"
}

@test "no remotes block in output" {
    bash "$SCRIPT"
    run ! grep -q 'remotes:' "$out/lefthook.yml"
    run ! grep -q 'git_url:' "$out/lefthook.yml"
}

@test "has pre-commit section with commands" {
    bash "$SCRIPT"
    grep -q '^pre-commit:' "$out/lefthook.yml"
    grep -q '  commands:' "$out/lefthook.yml"
}

@test "pre-commit merges commands from all fragments" {
    bash "$SCRIPT"
    grep -q 'gitleaks:' "$out/lefthook.yml"
    grep -q 'git-conflict-markers:' "$out/lefthook.yml"
    grep -q 'git-no-local-paths:' "$out/lefthook.yml"
    grep -q 'nix-flake-check:' "$out/lefthook.yml"
    grep -q 'ascii-check:' "$out/lefthook.yml"
    grep -q 'mdlint:' "$out/lefthook.yml"
    grep -q 'yamllint:' "$out/lefthook.yml"
    grep -q 'set-ref-resolution:' "$out/lefthook.yml"
}

@test "base fragment emits nix-flake-check for pre-commit and pre-push" {
    local real_dir
    real_dir="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/setting/integrations/lefthook"
    FRAGMENTS_DIR="$real_dir"
    export FRAGMENTS_DIR
    FRAGMENTS="base" bash "$SCRIPT"

    local precommit_section prepush_section
    precommit_section="$(awk '/^pre-commit:/,/^pre-push:/' "$out/lefthook.yml")"
    prepush_section="$(awk '/^pre-push:/,0' "$out/lefthook.yml")"
    echo "$precommit_section" | grep -q 'nix-flake-check:'
    echo "$precommit_section" | grep -Fq 'glob: "*.nix"'
    echo "$prepush_section" | grep -q 'nix-flake-check:'
    echo "$prepush_section" | grep -Fq 'run: nix flake check --option accept-flake-config false'
    echo "$prepush_section" | grep -Fq 'timeout: 600s'
}

@test "both flake-check hooks disable interactive flake configuration prompts" {
    local real_dir
    real_dir="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/setting/integrations/lefthook"
    FRAGMENTS_DIR="$real_dir"
    export FRAGMENTS_DIR
    FRAGMENTS="base" bash "$SCRIPT"

    [ "$(grep -F -c 'nix flake check --option accept-flake-config false' "$out/lefthook.yml")" -eq 2 ]
    [ "$(grep -F -c 'nix flake check --option accept-flake-config false' "$real_dir/base.yml")" -eq 2 ]
}

@test "base fragment invokes consumer-provided ledger and namespace commands" {
    local real_dir
    real_dir="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/setting/integrations/lefthook"
    FRAGMENTS_DIR="$real_dir"
    export FRAGMENTS_DIR
    FRAGMENTS="base" bash "$SCRIPT"

    grep -q 'run: >' "$out/lefthook.yml"
    grep -q 'lefthook-namespace-limit flake/apps/default.nix' "$out/lefthook.yml"
    grep -Fq "git ls-files -z -- justfile '*.just' '**/justfile' '**/*.just' |" "$out/lefthook.yml"
    grep -Fq 'xargs -0 -r lefthook-namespace-limit flake/apps/default.nix' "$out/lefthook.yml"
    run ! grep -Fq '$(find .' "$out/lefthook.yml"
    grep -q 'run: lefthook-ledger-ids {staged_files}' "$out/lefthook.yml"
    run ! grep -q 'bash lib/lint-\(namespace-limit\|ledger-ids\)\.sh' "$out/lefthook.yml"
}

@test "bats tdd-order delegates the spec-dir selection to its runner" {
    local real_dir
    real_dir="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/setting/integrations/lefthook"
    FRAGMENTS_DIR="$real_dir"
    export FRAGMENTS_DIR
    FRAGMENTS="bats" bash "$SCRIPT"

    grep -Fq 'run: lefthook-tdd-order-bats-runner' "$out/lefthook.yml"
    run ! grep -Fq 'git ls-files -- tests/unit/' "$out/lefthook.yml"
}

@test "bats tdd-order carries no spec-dir logic in the assembled hook" {
    local real_dir
    real_dir="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/setting/integrations/lefthook"
    FRAGMENTS_DIR="$real_dir"
    export FRAGMENTS_DIR
    FRAGMENTS="bats" bash "$SCRIPT"

    run ! grep -Fq 'LEFTHOOK_TDD_SPEC_DIR=' "$out/lefthook.yml"
}

@test "no emitted consumer hook runs bash lib/" {
    local real_dir
    real_dir="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/setting/integrations/lefthook"
    FRAGMENTS_DIR="$real_dir"
    export FRAGMENTS_DIR
    FRAGMENTS="base nix shell ascii markdown yaml set" bash "$SCRIPT"

    run ! grep -E '(bash|sh) +lib/|REF_MATCH=lib/' "$out/lefthook.yml"
    grep -q 'run: lefthook-lint-arch-diagram {staged_files}' "$out/lefthook.yml"
    grep -q 'lefthook-lint-leaf-import {push_files}' "$out/lefthook.yml"
    grep -q 'SET_ROOT=set lefthook-skill-size-check' "$out/lefthook.yml"
}

@test "duplicate fragment names are emitted only once" {
    FRAGMENTS="base base nix nix" out="$out" bash "$SCRIPT"
    [ "$(grep -c '^    nix-flake-check:' "$out/lefthook.yml")" -eq 1 ]
    run grep -n 'nix-flake-check' "$out/lefthook.yml"
    [ "$(printf '%s\n' "$output" | wc -l)" -eq 1 ]
}

@test "has pre-push section with commands" {
    bash "$SCRIPT"
    grep -q '^pre-push:' "$out/lefthook.yml"
    grep -q 'push_files' "$out/lefthook.yml"
}

@test "pre-push merges commands from all fragments" {
    bash "$SCRIPT"
    local prepush_section
    prepush_section="$(awk '/^pre-push:/,0' "$out/lefthook.yml")"
    echo "$prepush_section" | grep -q 'ascii-check:'
    echo "$prepush_section" | grep -q 'mdlint:'
    echo "$prepush_section" | grep -q 'yamllint:'
    echo "$prepush_section" | grep -q 'set-ref-resolution:'
}

@test "fragments without commands do not add empty sections" {
    for name in base ascii markdown yaml rubocop rspec reek brakeman bundle-audit; do
        printf '%s\n' "---" >"$FRAGMENTS_DIR/$name.yml"
    done
    printf '%s\n' "---" >"$FRAGMENTS_DIR/set.yml"
    bash "$SCRIPT"
    run ! grep -q '^pre-commit:' "$out/lefthook.yml"
    run ! grep -q '^pre-push:' "$out/lefthook.yml"
}

@test "assembles real fragments from setting/integrations/lefthook" {
    local real_dir
    real_dir="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/setting/integrations/lefthook"
    FRAGMENTS_DIR="$real_dir"
    export FRAGMENTS_DIR
    bash "$SCRIPT"
    [ -f "$out/lefthook.yml" ]
    # #102 FLIP: no remotes anywhere in the emitted lefthook.
    run ! grep -q 'remotes:' "$out/lefthook.yml"
    run ! grep -q 'git_url:' "$out/lefthook.yml"
    grep -q '^pre-commit:' "$out/lefthook.yml"
    grep -q '^pre-push:' "$out/lefthook.yml"
    grep -q 'markdownlint:' "$out/lefthook.yml"
    grep -Fq 'run: lefthook-gitleaks {staged_files}' "$out/lefthook.yml"
    grep -Fq 'run: lefthook-git-conflict-markers {staged_files}' \
        "$out/lefthook.yml"
    grep -Fq 'run: lefthook-git-no-local-paths {staged_files}' \
        "$out/lefthook.yml"
    run ! grep -q 'exclude:.*SPEC' "$out/lefthook.yml"
    grep -q 'yamllint:' "$out/lefthook.yml"
    grep -q 'set-ref-resolution:' "$out/lefthook.yml"
    grep -q 'set-bundle-content:' "$out/lefthook.yml"
    grep -q 'rubocop:' "$out/lefthook.yml"
    grep -q 'rspec:' "$out/lefthook.yml"
    grep -q 'reek:' "$out/lefthook.yml"
    grep -q 'brakeman:' "$out/lefthook.yml"
    grep -q 'bundle-audit:' "$out/lefthook.yml"
    grep -q 'unicode-lint:' "$out/lefthook.yml"
    grep -Fq 'run: lefthook-unicode-lint {staged_files}' \
        "$out/lefthook.yml"
    grep -Fq 'timeout: 90s' "$out/lefthook.yml"
    grep -Fq "exclude: '\\.(gif|png|jpg|jpeg|ico|webp|bmp|tiff|pdf|woff2?|ttf|eot|mp[34]|wav|ogg|zip|gz|tar|iso)$'" "$out/lefthook.yml"
    grep -q 'bundle exec rspec' "$out/lefthook.yml"
    grep -q 'bundle exec rubocop --fail-fast --force-exclusion {staged_files}' \
        "$out/lefthook.yml"
    awk '
        /^pre-push:/ { push = 1 }
        push && /rubocop:/ { rubocop = 1; next }
        rubocop && /glob: "\*\*\/\*\.rb"/ { found = 1 }
        END { exit !found }
    ' "$out/lefthook.yml"
    run grep -F 'run: bundle exec reek {staged_files}' "$out/lefthook.yml"
    [ "$status" -eq 0 ]
    [ "$output" = '      run: bundle exec reek {staged_files}' ]
    run grep -F 'run: bundle exec bundle-audit check --update' "$out/lefthook.yml"
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = '      run: bundle exec bundle-audit check --update' ]
    [ "${lines[1]}" = '      run: bundle exec bundle-audit check --update' ]
}

@test "FRAGMENTS=base+reek includes only reek commands" {
    FRAGMENTS="base reek" bash "$SCRIPT"
    grep -q 'reek:' "$out/lefthook.yml"
    run ! grep -q 'brakeman' "$out/lefthook.yml"
    run ! grep -q 'bundle-audit' "$out/lefthook.yml"
}

@test "FRAGMENTS=base+brakeman includes only brakeman commands" {
    FRAGMENTS="base brakeman" bash "$SCRIPT"
    grep -q 'brakeman:' "$out/lefthook.yml"
    run ! grep -q 'reek' "$out/lefthook.yml"
    run ! grep -q 'bundle-audit' "$out/lefthook.yml"
}

@test "FRAGMENTS=base+bundle-audit includes only bundle-audit commands" {
    FRAGMENTS="base bundle-audit" bash "$SCRIPT"
    grep -q 'bundle-audit:' "$out/lefthook.yml"
    run ! grep -q 'reek' "$out/lefthook.yml"
    run ! grep -q 'brakeman' "$out/lefthook.yml"
}

@test "FRAGMENTS restricts included fragments" {
    FRAGMENTS="base markdown" bash "$SCRIPT"
    grep -q 'mdlint' "$out/lefthook.yml"
    run ! grep -q 'yamllint' "$out/lefthook.yml"
    run ! grep -q 'ascii-check' "$out/lefthook.yml"
    run ! grep -q 'set-ref-resolution' "$out/lefthook.yml"
}

@test "FRAGMENTS=base produces security pre-commit commands" {
    FRAGMENTS="base" bash "$SCRIPT"
    grep -q '^pre-commit:' "$out/lefthook.yml"
    grep -q 'gitleaks:' "$out/lefthook.yml"
    grep -q 'git-conflict-markers:' "$out/lefthook.yml"
    grep -q 'git-no-local-paths:' "$out/lefthook.yml"
    run ! grep -q '^pre-push:' "$out/lefthook.yml"
    run ! grep -q 'remotes:' "$out/lefthook.yml"
}

@test "FRAGMENTS=base+ascii includes ascii commands" {
    FRAGMENTS="base ascii" bash "$SCRIPT"
    grep -q 'ascii-check:' "$out/lefthook.yml"
    run ! grep -q 'yamllint' "$out/lefthook.yml"
}

@test "FRAGMENTS with real fragments -- nix only" {
    local real_dir
    real_dir="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/setting/integrations/lefthook"
    FRAGMENTS_DIR="$real_dir"
    export FRAGMENTS_DIR
    FRAGMENTS="base nix ascii" bash "$SCRIPT"
    # #102 FLIP: no remotes from any fragment.
    run ! grep -q 'remotes:' "$out/lefthook.yml"
    run ! grep -q 'git_url:' "$out/lefthook.yml"
    run ! grep -q 'nix-lefthook-markdownlint' "$out/lefthook.yml"
    run ! grep -q 'nix-lefthook-yamllint' "$out/lefthook.yml"
    run ! grep -q 'set-ref-resolution' "$out/lefthook.yml"
}

@test "FRAGMENTS=base+set includes set commands" {
    FRAGMENTS="base set" bash "$SCRIPT"
    grep -q 'set-ref-resolution:' "$out/lefthook.yml"
    run ! grep -q 'mdlint' "$out/lefthook.yml"
}

@test "FRAGMENTS=base+rubocop includes only rubocop commands" {
    FRAGMENTS="base rubocop" bash "$SCRIPT"
    grep -q 'rubocop:' "$out/lefthook.yml"
    run ! grep -q 'mdlint' "$out/lefthook.yml"
    run ! grep -q 'yamllint' "$out/lefthook.yml"
}

@test "FRAGMENTS=base+rspec includes only rspec commands" {
    FRAGMENTS="base rspec" bash "$SCRIPT"
    grep -q 'rspec:' "$out/lefthook.yml"
    run ! grep -q 'rubocop' "$out/lefthook.yml"
    run ! grep -q 'mdlint' "$out/lefthook.yml"
    run ! grep -q 'yamllint' "$out/lefthook.yml"
}

@test "no remotes even with set-only fragment" {
    FRAGMENTS="set" bash "$SCRIPT"
    run ! grep -q 'remotes:' "$out/lefthook.yml"
    run ! grep -q 'git_url:' "$out/lefthook.yml"
}

@test "set fragment commands in pre-commit and pre-push" {
    FRAGMENTS="base set" bash "$SCRIPT"
    local precommit_section prepush_section
    precommit_section="$(awk '/^pre-commit:/,/^pre-push:/' "$out/lefthook.yml")"
    prepush_section="$(awk '/^pre-push:/,0' "$out/lefthook.yml")"
    echo "$precommit_section" | grep -q 'set-ref-resolution:'
    echo "$prepush_section" | grep -q 'set-ref-resolution:'
}

@test "real set fragment includes both checks" {
    local real_dir
    real_dir="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/setting/integrations/lefthook"
    FRAGMENTS_DIR="$real_dir"
    export FRAGMENTS_DIR
    FRAGMENTS="base set" bash "$SCRIPT"
    grep -q 'set-ref-resolution:' "$out/lefthook.yml"
    grep -q 'set-bundle-content:' "$out/lefthook.yml"
    grep -q 'lefthook-ref-resolve-check' "$out/lefthook.yml"
    grep -q 'lefthook-bundle-content-check' "$out/lefthook.yml"
}

# ======== repo-local fragment (#126) ========

@test "lefthook-repo.yml in CWD is included in assembly" {
    local workdir
    workdir="$(mktemp -d)"
    git -C "$workdir" init -q
    {
        printf '%s\n' "---"
        write_commands pre-commit taplo "*.toml" staged_files
        write_commands pre-push taplo "*.toml" push_files
    } >"$workdir/lefthook-repo.yml"
    cd "$workdir"
    bash "$SCRIPT"
    grep -q 'taplo:' "$out/lefthook.yml"
    grep -q 'lefthook-taplo' "$out/lefthook.yml"
    # standard fragment commands also present
    grep -q 'ascii-check:' "$out/lefthook.yml"
    grep -q 'mdlint:' "$out/lefthook.yml"
    rm -rf "$workdir"
}

@test "repo-local pre-commit commands merge with standard fragments" {
    local workdir
    workdir="$(mktemp -d)"
    {
        printf '%s\n' "---"
        write_commands pre-commit taplo "*.toml" staged_files
    } >"$workdir/lefthook-repo.yml"
    cd "$workdir"
    bash "$SCRIPT"
    local precommit_section
    precommit_section="$(awk '/^pre-commit:/,/^pre-push:/' "$out/lefthook.yml")"
    echo "$precommit_section" | grep -q 'taplo:'
    echo "$precommit_section" | grep -q 'ascii-check:'
    rm -rf "$workdir"
}

@test "repo-local pre-push commands merge with standard fragments" {
    local workdir
    workdir="$(mktemp -d)"
    {
        printf '%s\n' "---"
        write_commands pre-push taplo "*.toml" push_files
    } >"$workdir/lefthook-repo.yml"
    cd "$workdir"
    bash "$SCRIPT"
    local prepush_section
    prepush_section="$(awk '/^pre-push:/,0' "$out/lefthook.yml")"
    echo "$prepush_section" | grep -q 'taplo:'
    echo "$prepush_section" | grep -q 'ascii-check:'
    rm -rf "$workdir"
}

@test "repo-local command colliding with a standard command is emitted once" {
    local workdir
    workdir="$(mktemp -d)"
    git -C "$workdir" init -q
    {
        printf '%s\n' "---"
        write_commands pre-commit nix-flake-check "*.nix" staged_files
        write_commands pre-push nix-flake-check "*.nix" push_files
    } >"$workdir/lefthook-repo.yml"
    cd "$workdir"
    FRAGMENTS="base" bash "$SCRIPT"

    [ "$(grep -c '^    nix-flake-check:' "$out/lefthook.yml")" -eq 2 ]
    cp "$out/lefthook.yml" lefthook.yml
    run lefthook dump
    [ "$status" -eq 0 ]
    rm -rf "$workdir"
}

@test "no lefthook-repo.yml means no repo-local commands" {
    local workdir
    workdir="$(mktemp -d)"
    cd "$workdir"
    bash "$SCRIPT"
    run ! grep -q 'taplo' "$out/lefthook.yml"
    rm -rf "$workdir"
}

@test "repo-local fragment alone creates hook sections" {
    # All standard fragments empty -- repo-local is the only source
    for name in base nix shell rubocop rspec reek brakeman bundle-audit ascii markdown yaml set; do
        printf '%s\n' "---" >"$FRAGMENTS_DIR/$name.yml"
    done
    local workdir
    workdir="$(mktemp -d)"
    {
        printf '%s\n' "---"
        write_commands pre-commit taplo "*.toml" staged_files
    } >"$workdir/lefthook-repo.yml"
    cd "$workdir"
    bash "$SCRIPT"
    grep -q '^pre-commit:' "$out/lefthook.yml"
    grep -q 'taplo:' "$out/lefthook.yml"
    rm -rf "$workdir"
}

# ======== migration overlay (#281) ========

@test "MIGRATION_HAS_OVERLAY adds extends reference for lefthook-migration.yml" {
    MIGRATION_HAS_OVERLAY=1 bash "$SCRIPT"
    grep -q '^extends:' "$out/lefthook.yml"
    grep -q 'lefthook-migration.yml' "$out/lefthook.yml"
}

@test "MIGRATION_HAS_OVERLAY=1 with overrides emits both extends entries" {
    local workdir
    workdir="$(mktemp -d)"
    printf '%s\n' '---' 'pre-commit:' '  commands:' '    mdlint:' '      skip: true' \
        >"$workdir/lefthook-overrides.yml"
    cd "$workdir"
    MIGRATION_HAS_OVERLAY=1 bash "$SCRIPT"
    grep -q 'lefthook-overrides.yml' "$out/lefthook.yml"
    grep -q 'lefthook-migration.yml' "$out/lefthook.yml"
    rm -rf "$workdir"
}

@test "no MIGRATION_HAS_OVERLAY means no migration extends reference" {
    bash "$SCRIPT"
    run ! grep -q 'lefthook-migration.yml' "$out/lefthook.yml"
}

@test "MIGRATION_SKIPS injects skip:true for named commands" {
    MIGRATION_SKIPS="gitleaks" bash "$SCRIPT"
    # skip:true must appear on the line immediately after gitleaks:
    grep -A1 '    gitleaks:$' "$out/lefthook.yml" | grep -q 'skip: true'
}

@test "MIGRATION_SKIPS with multiple commands skips all" {
    MIGRATION_SKIPS="gitleaks git-conflict-markers" bash "$SCRIPT"
    grep -A1 '    gitleaks:$' "$out/lefthook.yml" | grep -q 'skip: true'
    grep -A1 '    git-conflict-markers:$' "$out/lefthook.yml" | grep -q 'skip: true'
    # Unskipped command should NOT have skip:true
    ! grep -A1 '    git-no-local-paths:$' "$out/lefthook.yml" | grep -q 'skip: true'
}

@test "MIGRATION_SKIPS without MIGRATION_HAS_OVERLAY still injects skips" {
    MIGRATION_SKIPS="gitleaks" bash "$SCRIPT"
    grep -A1 '    gitleaks:$' "$out/lefthook.yml" | grep -q 'skip: true'
    run ! grep -q 'lefthook-migration.yml' "$out/lefthook.yml"
}

@test "empty MIGRATION_SKIPS does not inject any skips" {
    MIGRATION_SKIPS="" bash "$SCRIPT"
    run ! grep -q 'skip: true' "$out/lefthook.yml"
}

# ======== migration overlay assembly (#281) ========

@test "migration overlay assembler produces lefthook-migration.yml" {
    local overlay_dir
    overlay_dir="$(mktemp -d)"
    {
        printf '%s\n' "---"
        write_commands pre-commit vulnix-scan "*.nix" staged_files
    } >"$overlay_dir/nix.yml"
    MIGRATION_OVERLAY_DIR="$overlay_dir" \
        FRAGMENTS="nix" \
        bash "$BATS_TEST_DIRNAME/../setting/lib/assemble-migration-overlay.sh"
    [ -f "$out/lefthook-migration.yml" ]
    rm -rf "$overlay_dir"
}

@test "migration overlay starts with YAML marker and advisory header" {
    local overlay_dir
    overlay_dir="$(mktemp -d)"
    {
        printf '%s\n' "---"
        write_commands pre-commit vulnix-scan "*.nix" staged_files
    } >"$overlay_dir/nix.yml"
    MIGRATION_OVERLAY_DIR="$overlay_dir" \
        FRAGMENTS="nix" \
        bash "$BATS_TEST_DIRNAME/../setting/lib/assemble-migration-overlay.sh"
    head -1 "$out/lefthook-migration.yml" | grep -q '^---$'
    grep -q 'advisory' "$out/lefthook-migration.yml"
    rm -rf "$overlay_dir"
}

@test "migration overlay wraps run commands with advisory exit" {
    local overlay_dir
    overlay_dir="$(mktemp -d)"
    {
        printf '%s\n' "---"
        write_commands pre-commit vulnix-scan "*.nix" staged_files
    } >"$overlay_dir/nix.yml"
    MIGRATION_OVERLAY_DIR="$overlay_dir" \
        FRAGMENTS="nix" \
        bash "$BATS_TEST_DIRNAME/../setting/lib/assemble-migration-overlay.sh"
    # The run line should end with "; true" for advisory non-blocking mode
    grep -q 'run: lefthook-vulnix-scan {staged_files}; true' \
        "$out/lefthook-migration.yml"
    rm -rf "$overlay_dir"
}

@test "migration overlay merges pre-commit and pre-push" {
    local overlay_dir
    overlay_dir="$(mktemp -d)"
    {
        printf '%s\n' "---"
        write_commands pre-commit vulnix-scan "*.nix" staged_files
        write_commands pre-push vulnix-scan "*.nix" push_files
    } >"$overlay_dir/nix.yml"
    MIGRATION_OVERLAY_DIR="$overlay_dir" \
        FRAGMENTS="nix" \
        bash "$BATS_TEST_DIRNAME/../setting/lib/assemble-migration-overlay.sh"
    grep -q '^pre-commit:' "$out/lefthook-migration.yml"
    grep -q '^pre-push:' "$out/lefthook-migration.yml"
    # Both sections should have advisory wrapping
    local precommit_run prepush_run
    precommit_run="$(awk '/^pre-commit:/,/^pre-push:/' "$out/lefthook-migration.yml" | grep 'run:')"
    prepush_run="$(awk '/^pre-push:/,0' "$out/lefthook-migration.yml" | grep 'run:')"
    echo "$precommit_run" | grep -q '; true'
    echo "$prepush_run" | grep -q '; true'
    rm -rf "$overlay_dir"
}

@test "migration overlay respects FRAGMENTS filter" {
    local overlay_dir
    overlay_dir="$(mktemp -d)"
    {
        printf '%s\n' "---"
        write_commands pre-commit vulnix-scan "*.nix" staged_files
    } >"$overlay_dir/nix.yml"
    {
        printf '%s\n' "---"
        write_commands pre-commit new-mdlint "*.md" staged_files
    } >"$overlay_dir/markdown.yml"
    MIGRATION_OVERLAY_DIR="$overlay_dir" \
        FRAGMENTS="nix" \
        bash "$BATS_TEST_DIRNAME/../setting/lib/assemble-migration-overlay.sh"
    grep -q 'vulnix-scan' "$out/lefthook-migration.yml"
    run ! grep -q 'new-mdlint' "$out/lefthook-migration.yml"
    rm -rf "$overlay_dir"
}

@test "migration overlay skips missing fragment files" {
    local overlay_dir
    overlay_dir="$(mktemp -d)"
    {
        printf '%s\n' "---"
        write_commands pre-commit vulnix-scan "*.nix" staged_files
    } >"$overlay_dir/nix.yml"
    # No base.yml in overlay -- should not error
    MIGRATION_OVERLAY_DIR="$overlay_dir" \
        bash "$BATS_TEST_DIRNAME/../setting/lib/assemble-migration-overlay.sh"
    [ -f "$out/lefthook-migration.yml" ]
    grep -q 'vulnix-scan' "$out/lefthook-migration.yml"
    rm -rf "$overlay_dir"
}

@test "migration overlay with no matching fragments produces header-only file" {
    local overlay_dir
    overlay_dir="$(mktemp -d)"
    MIGRATION_OVERLAY_DIR="$overlay_dir" \
        FRAGMENTS="base" \
        bash "$BATS_TEST_DIRNAME/../setting/lib/assemble-migration-overlay.sh"
    [ -f "$out/lefthook-migration.yml" ]
    head -1 "$out/lefthook-migration.yml" | grep -q '^---$'
    run ! grep -q '^pre-commit:' "$out/lefthook-migration.yml"
    run ! grep -q '^pre-push:' "$out/lefthook-migration.yml"
    rm -rf "$overlay_dir"
}

@test "full expand: main skips + overlay advisory + extends wired" {
    local overlay_dir
    overlay_dir="$(mktemp -d)"
    {
        printf '%s\n' "---"
        write_commands pre-commit new-gitleaks "*.nix" staged_files
    } >"$overlay_dir/base.yml"
    # Assemble main with skips and overlay reference
    MIGRATION_SKIPS="gitleaks" \
        MIGRATION_HAS_OVERLAY=1 \
        bash "$SCRIPT"
    # Assemble overlay
    MIGRATION_OVERLAY_DIR="$overlay_dir" \
        FRAGMENTS="base" \
        bash "$BATS_TEST_DIRNAME/../setting/lib/assemble-migration-overlay.sh"
    # Main: gitleaks skipped, extends migration overlay
    grep -A1 '    gitleaks:$' "$out/lefthook.yml" | grep -q 'skip: true'
    grep -q 'lefthook-migration.yml' "$out/lefthook.yml"
    # Overlay: new-gitleaks advisory
    grep -q 'new-gitleaks' "$out/lefthook-migration.yml"
    grep -q '; true' "$out/lefthook-migration.yml"
    rm -rf "$overlay_dir"
}

@test "no migration state produces identical output to pre-281 behavior" {
    # Without any MIGRATION_ env vars, output is unchanged
    bash "$SCRIPT"
    local baseline
    baseline="$(cat "$out/lefthook.yml")"
    rm -f "$out/lefthook.yml"
    MIGRATION_SKIPS="" MIGRATION_HAS_OVERLAY="" bash "$SCRIPT"
    local with_empty
    with_empty="$(cat "$out/lefthook.yml")"
    [ "$baseline" = "$with_empty" ]
}

# ---- #421-adjacent: the hook's ceiling must not sit below CI's own ----------
# The pre-commit and pre-push `nix flake check` ran under `timeout 60`. This
# repository's own check takes minutes -- 334s measured cold on an M4 -- so the
# hook could not pass here, ever, and a timeout kill is reported by lefthook as
# a FAILED CHECK rather than as a timeout. The autonomous loop then spent
# repair rounds "fixing" a check that only needed time: 22 kills at exactly
# 60.0x seconds in one 48h window on this repository alone.
#
# The number is now CI's own bound (`guardrails.yml`'s `flake-check-timeout`
# default), so the local gate and the remote gate refuse the same runs. It is a
# RUNAWAY guard, not a performance budget.

@test "the hook's flake-check ceiling equals the CI workflow's own default" {
    local base workflow hook_timeout ci_timeout
    base="$BATS_TEST_DIRNAME/../setting/integrations/lefthook/base.yml"
    workflow="$BATS_TEST_DIRNAME/../.github/workflows/guardrails.yml"

    hook_timeout="$(awk '
        /^    nix-flake-check:/ { in_check = 1; next }
        in_check && /^    [a-z]/ { in_check = 0 }
        in_check && /^      timeout:/ {
            sub(/^ *timeout: /, "")
            sub(/s$/, "")
            print
        }
    ' "$base" | sort -u)"
    ci_timeout="$(sed -n '/flake-check-timeout:/,/^      [a-z]/p' "$workflow" |
        sed -n 's/^ *default: "\([0-9]*\)".*/\1/p' | head -1)"

    [ -n "$hook_timeout" ]
    [ -n "$ci_timeout" ]
    # One value across both hooks, and that value is CI's.
    [ "$(printf '%s\n' "$hook_timeout" | wc -l | tr -d ' ')" = 1 ]
    [ "$hook_timeout" = "$ci_timeout" ]
}

@test "the materialized lefthook.yml carries the same ceiling as its fragment" {
    local base materialized
    base="$(awk '
        /^    nix-flake-check:/ { in_check = 1; next }
        in_check && /^    [a-z]/ { in_check = 0 }
        in_check && /^      timeout:/ {
            sub(/^ *timeout: /, "")
            sub(/s$/, "")
            print
        }
    ' "$BATS_TEST_DIRNAME/../setting/integrations/lefthook/base.yml" | sort -u)"
    materialized="$(awk '
        /^    nix-flake-check:/ { in_check = 1; next }
        in_check && /^    [a-z]/ { in_check = 0 }
        in_check && /^      timeout:/ {
            sub(/^ *timeout: /, "")
            sub(/s$/, "")
            print
        }
    ' "$BATS_TEST_DIRNAME/../lefthook.yml" | sort -u)"
    [ -n "$base" ]
    [ "$base" = "$materialized" ]
}

@test "the Bats timeout defaults are preserved in the materialized hook" {
    local fragment materialized
    fragment="$BATS_TEST_DIRNAME/../setting/integrations/lefthook/bats.yml"
    materialized="$BATS_TEST_DIRNAME/../lefthook.yml"

    local fragment_parse fragment_unit materialized_parse materialized_unit
    fragment_parse="$(awk '
        /^    bats-parse:/ { in_cmd = 1; next }
        in_cmd && /^    [a-z]/ { in_cmd = 0 }
        in_cmd && /^      timeout:/ {
            sub(/^ *timeout: /, "")
            sub(/s$/, "")
            print
        }
    ' "$fragment")"
    fragment_unit="$(awk '
        /^    bats-unit:/ { in_cmd = 1; next }
        in_cmd && /^    [a-z]/ { in_cmd = 0 }
        in_cmd && /^      timeout:/ {
            sub(/^ *timeout: /, "")
            sub(/s$/, "")
            print
        }
    ' "$fragment")"
    materialized_parse="$(awk '
        /^    bats-parse:/ { in_cmd = 1; next }
        in_cmd && /^    [a-z]/ { in_cmd = 0 }
        in_cmd && /^      timeout:/ {
            sub(/^ *timeout: /, "")
            sub(/s$/, "")
            print
        }
    ' "$materialized")"
    materialized_unit="$(awk '
        /^    bats-unit:/ { in_cmd = 1; next }
        in_cmd && /^    [a-z]/ { in_cmd = 0 }
        in_cmd && /^      timeout:/ {
            sub(/^ *timeout: /, "")
            sub(/s$/, "")
            print
        }
    ' "$materialized")"

    [ "$fragment_parse" = 60 ]
    [ "$fragment_unit" = 900 ]
    [ "$materialized_parse" = "$fragment_parse" ]
    [ "$materialized_unit" = "$fragment_unit" ]
}

# ---- the pre-push flake check is not gated on *.nix -------------------------
# `nix flake check` validates the whole tree -- markdown, YAML, shell,
# dictionaries, the emitted lefthook config. Gating it on `*.nix` meant every
# non-nix change reached CI ungated by it, while CI ran it unconditionally: a
# config edit or a doc could only fail remotely. MEASURED: a one-sided edit to
# `file_size_limits.yml` passed the local gate and failed CI on
# `compose-setting`, because the commit touched no .nix file.

prepush_flake_check_block() {
    sed -n '/^pre-push:/,$p' "$1" | sed -n '/^    nix-flake-check:/,/^    [a-z]/p'
}

@test "the pre-push nix-flake-check carries NO glob in the fragment" {
    run prepush_flake_check_block "$BATS_TEST_DIRNAME/../setting/integrations/lefthook/base.yml"
    [ "$status" -eq 0 ]
    [[ "$output" == *"nix flake check"* ]]
    [[ "$output" != *"glob:"* ]]
}

@test "the pre-push nix-flake-check carries NO glob in the materialized file" {
    run prepush_flake_check_block "$BATS_TEST_DIRNAME/../lefthook.yml"
    [ "$status" -eq 0 ]
    [[ "$output" == *"nix flake check"* ]]
    [[ "$output" != *"glob:"* ]]
}

@test "the pre-COMMIT nix-flake-check keeps its glob -- cheap stays cheap" {
    # The expensive full-tree run belongs at the push, not on every commit.
    run bash -c "sed -n '/^pre-commit:/,/^pre-push:/p' '$BATS_TEST_DIRNAME/../setting/integrations/lefthook/base.yml' | sed -n '/^    nix-flake-check:/,/^    [a-z]/p'"
    [ "$status" -eq 0 ]
    [[ "$output" == *'glob: "*.nix"'* ]]
}
