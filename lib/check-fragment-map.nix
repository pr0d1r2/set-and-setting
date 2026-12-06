# check-fragment-map.nix -- single source of truth for check-name-to-fragment.
# Maps every known check (pinned flake checks from checksFor + lefthook-only
# commands from integration fragments) to its owning fragment. Used by:
#   - checksFor (validates its check names match)
#   - flake.nix (serializes as CHECK_FRAGMENT_MAP env var for shell scripts)
#   - migrate.sh (replaces hardcoded case statements)
# Adding a new check here + its mk*Check helper (or lefthook fragment command)
# is the ONLY step needed; migrate.sh auto-discovers it via the env var.
let
  requiredStatusContexts = import ./workflow-status-contexts.nix {
    callerWorkflow = ../setting/scaffold/leaf-ci.yml;
    reusableWorkflow = ../.github/workflows/guardrails.yml;
  };
in
{
  validFragments = [
    "actions"
    "base"
    "nix"
    "shell"
    "ruby"
    "rubocop"
    "rspec"
    "reek"
    "brakeman"
    "bundle-audit"
    "ascii"
    "markdown"
    "yaml"
    "toml"
    "just"
    "xml"
    "tcl"
    "awk"
    "set"
    "bats"
  ];

  # Fragment -> list of check names. Includes BOTH pinned checks (checksFor)
  # and lefthook-only commands (fragment YAML). The migrate equivalence gate
  # and carry-through logic use this to classify any check it encounters.
  checksPerFragment = {
    actions = [
      "actionlint"
      "ci-lint-token"
      "ci-lint-qemu-order"
      "ci-lint-sha"
    ];
    base = [
      "gitleaks"
      "git-conflict-markers"
      "git-no-local-paths"
      "execute-permissions"
      "file-size-check"
      "linter-coverage"
      "trailing-whitespace"
      "missing-final-newline"
      "editorconfig-checker"
      "typos"
      "nix-flake-check"
      "commit-msg-lint"
      "changelog-touched"
      "ledger-ids"
      "namespace-limit"
      "fragment-lint-output"
      "fragment-lint-timeout"
      "fragment-lint-logicless"
    ];
    nix = [
      "flake-manifest"
      "nixfmt"
      "statix"
      "deadnix"
      "nix-no-embedded-shell"
      "nix-flake-lock-budget"
      "leaf-import"
      "watch-file"
    ];
    shell = [
      "shellcheck"
      "shfmt"
      "no-shell-functions"
      "lint-noexec"
    ];
    ruby = [ ];
    rubocop = [
      "rubocop"
    ];
    rspec = [
      "rspec"
    ];
    reek = [ "reek" ];
    brakeman = [ "brakeman" ];
    bundle-audit = [ "bundle-audit" ];
    ascii = [
      "ascii-only"
      "unicode-lint"
    ];
    markdown = [
      "markdownlint"
      "markdownlint-agentic"
      "lint-arch-diagram"
      "lint-badge-version"
      "lint-badge-order"
    ];
    yaml = [
      "yamllint"
    ];
    toml = [ "taplo" ];
    just = [
      "justfile-alphabetical"
      "justfile-no-embedded-shell"
    ];
    xml = [ "xmllint" ];
    tcl = [ "tcl-syntax" ];
    awk = [ "gawk-lint" ];
    set = [
      "rekall-check"
      "rekall-gnu-sed"
      "set-skill-extension"
      "set-skill-size"
      "set-ref-resolution"
      "set-bundle-content"
      "skill-registered"
    ];
    bats = [
      "bats-parse"
      "bats-unit"
      "tdd-order-bats"
    ];
  };

  # Checks that have pinned flake check equivalents (mk*Check helpers).
  # checksFor builds derivations for exactly these; lefthook-only commands
  # (markdownlint, yamllint, set-*) are NOT here.
  pinnedChecks = {
    actions = [ "actionlint" ];
    base = [
      "gitleaks"
      "git-conflict-markers"
      "git-no-local-paths"
      "execute-permissions"
      "file-size-check"
      "linter-coverage"
      "trailing-whitespace"
      "missing-final-newline"
      "editorconfig-checker"
      "typos"
    ];
    nix = [
      "flake-manifest"
      "nixfmt"
      "statix"
      "deadnix"
      "nix-no-embedded-shell"
      "nix-flake-lock-budget"
    ];
    shell = [
      "shellcheck"
      "shfmt"
      "no-shell-functions"
    ];
    ruby = [ ];
    rubocop = [ ];
    rspec = [ ];
    reek = [ ];
    brakeman = [ ];
    bundle-audit = [ ];
    ascii = [
      "ascii-only"
    ];
    markdown = [ ];
    yaml = [ ];
    toml = [ "taplo" ];
    just = [ ];
    xml = [ ];
    tcl = [ ];
    awk = [ ];
    set = [
      "skill-registered"
      "set-skill-size"
    ];
    bats = [ ];
  };

  # File class -> checks that lint it. Classes are extensions without the
  # leading dot, except where a path shape is the discriminator. `all` is
  # used for checks that intentionally inspect the whole tree.
  coveragePerFileClass = {
    all = [
      "gitleaks"
      "git-conflict-markers"
      "git-no-local-paths"
      "execute-permissions"
      "file-size-check"
      "linter-coverage"
      "trailing-whitespace"
      "missing-final-newline"
      "editorconfig-checker"
      "typos"
      "commit-msg-lint"
      "changelog-touched"
      "ledger-ids"
      "ascii-only"
      "unicode-lint"
    ];
    nix = [
      "nix-flake-check"
      "flake-manifest"
      "nixfmt"
      "statix"
      "deadnix"
      "nix-no-embedded-shell"
      "nix-flake-lock-budget"
      "leaf-import"
      "rekall-gnu-sed"
      "namespace-limit"
      "watch-file"
      "lint-noexec"
    ];
    sh = [
      "shellcheck"
      "shfmt"
      "no-shell-functions"
      "lint-noexec"
      "rekall-gnu-sed"
    ];
    bash = [
      "shellcheck"
      "shfmt"
      "no-shell-functions"
      "lint-noexec"
      "rekall-gnu-sed"
    ];
    rb = [
      "rubocop"
      "reek"
    ];
    md = [
      "markdownlint"
      "markdownlint-agentic"
    ];
    "README.md" = [
      "lint-arch-diagram"
      "lint-badge-version"
      "lint-badge-order"
    ];
    yml = [
      "yamllint"
      "rekall-gnu-sed"
      "lint-noexec"
      "ci-lint-token"
      "ci-lint-qemu-order"
      "ci-lint-sha"
      "fragment-lint-output"
      "fragment-lint-timeout"
      "fragment-lint-logicless"
    ];
    yaml = [
      "yamllint"
      "rekall-gnu-sed"
      "lint-noexec"
      "fragment-lint-output"
      "fragment-lint-timeout"
      "fragment-lint-logicless"
    ];
    toml = [ "taplo" ];
    justfile = [
      "justfile-alphabetical"
      "justfile-no-embedded-shell"
    ];
    just = [
      "justfile-alphabetical"
      "justfile-no-embedded-shell"
      "namespace-limit"
    ];
    xml = [ "xmllint" ];
    tcl = [ "tcl-syntax" ];
    exp = [ "tcl-syntax" ];
    awk = [ "gawk-lint" ];
    ".github/workflows" = [
      "yamllint"
      "actionlint"
    ];
    "Gemfile" = [ "bundle-audit" ];
    "Gemfile.lock" = [ "bundle-audit" ];
    ".rekall/**" = [ "rekall-check" ];
    "set/**/*.md" = [
      "rekall-check"
      "set-skill-extension"
      "set-skill-size"
      "set-ref-resolution"
      "set-bundle-content"
      "skill-registered"
    ];
    "spec/" = [ "rspec" ];
    ".rubocop.yml" = [ "rubocop" ];
    ".reek.yml" = [ "reek" ];
    "config/brakeman.yml" = [ "brakeman" ];
    bats = [
      "bats-parse"
      "bats-unit"
      "tdd-order-bats"
    ];
  };

  # Tracked classes deliberately not linted. These are exclusions from the
  # coverage invariant, not checks.
  unlintedFileClasses = {
    lock = "generated";
  };

  # Human-readable trigger descriptions per fragment (for diagnostics).
  fragmentTriggers = {
    actions = "tracked .github/workflows/*.yml/*.yaml files";
    base = "always active";
    ascii = "always active";
    nix = "tracked *.nix files";
    shell = "tracked *.sh/*.bash files";
    ruby = "tracked Gemfile or *.gemspec files";
    rubocop = "tracked .rubocop.yml or *.gemspec files";
    rspec = "tracked spec/ files or .rspec";
    reek = "tracked .reek.yml";
    brakeman = "tracked config/brakeman.yml";
    bundle-audit = "tracked Gemfile.lock";
    markdown = "tracked *.md files";
    yaml = "tracked *.yml/*.yaml files";
    toml = "tracked *.toml files";
    set = "tracked set/*.md files";
    just = "tracked justfile or *.just files";
    xml = "tracked *.xml files";
    tcl = "tracked *.tcl or *.exp files";
    awk = "tracked *.awk files";
    bats = "tracked *.bats files";
  };

  # Fragment -> canonical repo units. This is consumed by canonFor, beside
  # checksFor and materializationFor's fragment selection.
  canonUnitsPerFragment = {
    actions = [ ];
    base = [
      "canonDocs"
      "canonGovernance"
    ];
    nix = [ "canonDevEnv" ];
    shell = [ ];
    ruby = [ ];
    rubocop = [ ];
    rspec = [ ];
    reek = [ ];
    brakeman = [ ];
    bundle-audit = [ ];
    ascii = [ ];
    markdown = [ ];
    yaml = [ ];
    toml = [ ];
    just = [ ];
    xml = [ ];
    tcl = [ ];
    awk = [ ];
    set = [ ];
    bats = [ ];
  };

  # Canon files that remain standard-owned after emission. Drift is an error;
  # docs and governance files are intentionally repo-owned after seeding.
  pinnedCanonPaths = [
    "flake.nix"
    ".gitignore"
    ".github/workflows/ci.yml"
  ];

  # GitHub composes a reusable workflow's check contexts as
  # "<caller job> / <reusable job>". Derive both halves from the standard-owned
  # workflow YAML so a job rename changes the tree and settings planes together.
  # branch-protection.sh, migrate.sh, and confirm.sh consume this value through
  # the serialized REQUIRED_STATUS_CONTEXTS environment variable.
  inherit requiredStatusContexts;
}
