set positional-arguments

rrt := "uv run --locked --no-sync --no-python-downloads research-repo-tools"
supplier := "uv run --isolated --locked --only-group tooling research-repo-tools"
supplier_update := "tooling"
bootstrap := "uv run --no-config --no-project --managed-python --script tooling/python-bootstrap.py"
managed := rrt + " toolchain run --"
managed_files := managed + " research-repo-tools files run"
paper_rrt := rrt + " --root . --config tooling/papers.toml"
paper_managed := paper_rrt + " toolchain run --"
paper_source := "delaunay-validation/validation.tex"
actions_inputs := ".github/workflows .github/actions"
markdown_inputs := "--include AGENTS.md --include README.md --include SECURITY.md --include delaunay-validation/README.md --include docs/BUILDING.md --include docs/SECURING.md"
toml_inputs := ".github/action-updates.toml delaunay-validation/inputs.toml dependency-sources.toml pyproject.toml rust-toolchain.toml tooling/papers.toml typos.toml"

[private]
_check-policy: lock-check justfile-check tools-check actions-check workflow-allowlist-check

[private]
_check-sources: python-check toml-check markdown-check shell-check workflow-check semgrep paper-inputs-check typos-check

[parallel]
[private]
_ci-validation: _check-sources semgrep-test test

# Check coupled workflow and composite Action pins offline.
actions-check:
    {{ rrt }} actions check --policy .github/action-updates.toml {{ actions_inputs }}

# Generate the changelog from authorized commits with the shared tooling.
changelog:
    {{ managed }} research-repo-tools changelog generate

# Preview the changelog without writing files.
changelog-preview *args:
    {{ managed }} research-repo-tools changelog generate --dry-run "$@"

# Check active tooling, documentation, workflow policy, and pinned inputs.
check: _check-policy _check-sources

# Run tooling checks, shared rule fixtures, and integration tests.
ci: _check-policy _ci-validation

# Remove obsolete shared tools, coverage and reviews and prune uv's cache. Preview with --dry-run.
clean *args:
    uv run --no-cache --locked --no-sync --no-python-downloads research-repo-tools clean "$@"

# Show the available commands when invoked without a recipe.
[default]
[private]
default: help

# Format active tooling and documentation explicitly.
fix:
    {{ rrt }} python fix
    just --fmt --unstable
    {{ managed }} taplo fmt {{ toml_inputs }}
    {{ managed_files }} {{ markdown_inputs }} -- rumdl fmt
    uv run --locked --no-sync shfmt -w scripts/*.sh

# List recipes and parameters in lexicographic order.
help:
    @just --justfile {{ quote(justfile()) }} --alias-style right --list

# Validate Just syntax and formatting without writing files.
justfile-check:
    just --fmt --check --unstable

# Verify that the committed lock agrees with the root manifest.
lock-check:
    uv lock --check --offline

# Check raw line lengths and Markdown style in the active documentation.
markdown-check:
    {{ rrt }} files check-lines --limit 160 {{ markdown_inputs }}
    {{ managed_files }} {{ markdown_inputs }} -- rumdl check

# Build and compare with the retained reviewer PDF without refreshing it.
paper-artifact-check: paper-check
    {{ paper_rrt }} papers check --paper validation --reference delaunay-validation/validation.pdf

# Build the pilot manuscript from its checked local scientific inputs.
paper-build: paper-inputs-check
    {{ paper_rrt }} toolchain check
    bash scripts/build-paper.sh

# Compile selected standalone manuscripts and clean their generated output.
paper-build-all:
    uv run --locked --no-sync --no-python-downloads python scripts/build_changed_papers.py build --all

# Compile selected standalone manuscripts and clean their generated output.
paper-build-selected *sources:
    uv run --locked --no-sync --no-python-downloads python scripts/build_changed_papers.py build "$@"

# Check TeX, compile, and validate required PDF content without tracked writes.
paper-check: paper-tex-fmt-check paper-tex-lint paper-build && paper-pdf-check

# Remove only generated paper build output.
paper-clean:
    rm -rf target/papers

# Check the pinned scientific input inventory and SHA-256 hashes.
paper-inputs-check:
    uv run --locked --no-sync --no-python-downloads python scripts/check_paper_inputs.py

# Check the existing generated PDF without compiling it.
paper-pdf-check:
    {{ paper_rrt }} papers check --paper validation

# Deliberately refresh the tracked reviewer PDF after all paper checks pass.
paper-refresh: paper-check
    {{ paper_rrt }} papers normalize --paper validation --output delaunay-validation/validation.pdf

# Install optional TeX tools after provisioning documented native prerequisites.
paper-setup: setup
    #!/usr/bin/env bash
    set -euo pipefail
    export PATH="/Library/TeX/texbin:$PATH"
    uv sync --locked --managed-python --group dev --group papers
    native_environment="$({{ paper_rrt }} tectonic discover --format shell)"
    eval "$native_environment"
    {{ paper_rrt }} validation require chktex
    {{ paper_rrt }} toolchain sync

# Format only the configured active manuscript.
paper-tex-fmt:
    {{ paper_managed }} tex-fmt {{ paper_source }}

# Check active manuscript formatting without edits.
paper-tex-fmt-check:
    {{ paper_managed }} tex-fmt --check {{ paper_source }}

# Lint active TeX using the existing system ChkTeX installation.
paper-tex-lint:
    #!/usr/bin/env bash
    set -euo pipefail
    export PATH="/Library/TeX/texbin:$PATH"
    {{ paper_rrt }} validation require chktex
    # Match the source repository: 24 conflicts with tex-fmt's figure labels.
    chktex -q -n 1 -n 8 -n 24 -n 46 {{ paper_source }}

# Check the complete Python inventory with inherited Ruff and ty versions.
python-check:
    {{ rrt }} python check

# Scan dependencies and reachable Git history using the shared managed scanners.
security: security-osv security-secrets

# Scan the root lockfile with the managed shared OSV command.
security-osv:
    {{ rrt }} security osv uv.lock

# Scan reachable Git history and current inputs with managed Gitleaks.
security-secrets *args:
    {{ rrt }} security secrets "$@"

# Audit workflow security with explicit offline or required-online settings.
security-workflows *args:
    {{ rrt }} zizmor check "$@"

# Scan workflow and action metadata with the selected shared rules.
semgrep:
    {{ rrt }} semgrep scan \
        --include ':(glob).github/workflows/**/*.yml' --include ':(glob).github/workflows/**/*.yaml' \
        --include ':(glob).github/actions/**/*.yml' --include ':(glob).github/actions/**/*.yaml' \
        --include ':(glob)**/action.yml' --include ':(glob)**/action.yaml'
    {{ rrt }} semgrep check-reports

# Exercise the fixtures shipped with the selected shared rules.
semgrep-test:
    {{ rrt }} semgrep check-fixtures

# Validate the shared rules with the locked scanner.
semgrep-validate:
    {{ rrt }} semgrep validate

# Install the declared base tools and synchronize the root environment.
setup:
    uv run --locked --managed-python --only-group tooling research-repo-tools setup

# Preview the configured supplier update or an exact release and its workflow pins.
shared-python-plan version="auto":
    if [ "$1" = auto ]; then \
        {{ supplier }} deps update-python --adopt-supplier {{ supplier_update }} --dry-run; \
    else \
        {{ bootstrap }} "$1" --dry-run; \
    fi

# Apply the reviewed supplier plan, using auto or the previewed exact release.
shared-python-update version plan_id="":
    if [ "$1" = auto ]; then \
        {{ supplier }} deps update-python --adopt-supplier {{ supplier_update }} --apply-plan "${2:?Pass the plan ID from just shared-python-plan}"; \
    elif [ -n "$2" ]; then \
        {{ bootstrap }} "$1" --apply-plan "$2"; \
    else \
        {{ bootstrap }} "$1" --apply; \
    fi
    uv sync --locked --managed-python --group dev --group papers

# Compare the declared workflow pins with the published supplier release online.
shared-python-workflows-check:
    {{ supplier }} toolchain supplier-workflows-check

# Check shell syntax, formatting, and ShellCheck diagnostics.
shell-check:
    bash -n scripts/build-paper.sh scripts/ci-paper-setup.sh scripts/ci-paper-warmup.sh
    uv run --locked --no-sync shfmt -d scripts/*.sh
    uv run --locked --no-sync shellcheck scripts/*.sh

# Discover existing native TeX libraries through the shared implementation.
tectonic +args:
    {{ paper_rrt }} tectonic "$@"

# Inspect or export templates from the installed release.
templates +args:
    {{ rrt }} templates "$@"

# Run manuscript policy and integration tests in the root environment.
test:
    uv run --locked --no-sync --no-python-downloads --group papers pytest tests/papers

# Check active TOML declarations with managed Taplo.
toml-check:
    {{ managed }} taplo fmt --check {{ toml_inputs }}

# Verify the inherited compiler and base tools, optionally selecting --tool NAME.
tools-check *args:
    {{ rrt }} toolchain check "$@"

# Export verified managed tool paths for GitHub Actions.
tools-export *args:
    {{ rrt }} toolchain export "$@"

# Run a command with the verified toolchain or a selection of managed tools.
tools-run +args:
    {{ rrt }} toolchain run "$@"

# Install or repair the managed tools, optionally selecting --tool NAME.
tools-sync *args:
    {{ rrt }} toolchain sync "$@"

# Install only the pinned release binaries without building Cargo tools.
tools-sync-binaries:
    uv run --locked --no-sync --no-python-downloads python -I -X utf8 -m research_repo_tools toolchain sync-binaries

# Check spelling in active tooling and guidance, excluding stored manuscripts.
typos-check:
    {{ managed_files }} {{ markdown_inputs }} --include scripts --include tests -- typos

# Upgrade uv, base tools and Python dependencies, then audit the final lock.
update: update-uv update-tools update-python-dependencies security-osv

# Update the maintainer-owned coupled Action pins in the checked scope.
update-actions *args:
    {{ rrt }} actions update --policy .github/action-updates.toml {{ actions_inputs }} "$@"

# Update dependencies and synchronize the paper extras after any reviewed workflow migration.
update-python-dependencies:
    {{ supplier }} deps update-python --all-projects --adopt-supplier {{ supplier_update }}
    uv sync --locked --managed-python --group dev --group papers

# Upgrade declared base tools and their pins or preview with --dry-run.
update-tools *args:
    {{ rrt }} toolchain upgrade "$@"

# Reconcile the uv pin through its installation owner or preview with --dry-run.
update-uv *args:
    uv run --no-config --no-sync --no-python-downloads research-repo-tools deps update-uv "$@"

# Require every external action to match the committed selected-actions policy.
workflow-allowlist-check:
    {{ rrt }} actions allowlist --policy .github/settings/actions-selected.json {{ actions_inputs }}

# Validate workflow syntax, YAML policy, and pinned-action security.
workflow-check:
    uv run --locked --no-sync actionlint
    uv run --locked --no-sync yamllint .github .coderabbit.yaml .yamllint.yml
    {{ rrt }} zizmor check --offline
