# Building papers

All commands run through the root Justfile and the single root Python
environment and lockfile. The Delaunay validation manuscript is the initial
reproducible pilot. All nine available standalone TeX sources can also be built.
Stored PDF-only papers remain reference documents because their source is not
present here.

## Prerequisites

On macOS, both the root setup and paper builds require Apple silicon. Use a
native arm64 shell and Python interpreter. The locked Semgrep release ships
only an arm64 wheel for macOS.

Complete the [root setup](../README.md#quickstart). Paper tools are a separate
opt-in configuration in `tooling/papers.toml`, sharing the root Rust and Python
selectors. That configuration pins Tectonic and tex-fmt. Install ChkTeX using a
TeX distribution or system package manager.

- macOS: Xcode Command Line Tools and
  `brew install freetype graphite2 icu4c libpng pkgconf zlib`. Existing
  MacTeX/BasicTeX tools are discovered at `/Library/TeX/texbin`.
- Linux: a native C/C++ build toolchain, pkg-config, and development packages for
  fontconfig, FreeType, Graphite2/HarfBuzz, ICU, libpng, OpenSSL, and zlib.
- Windows MSVC: Visual Studio C++ Build Tools, a Windows SDK, Git for Windows
  with POSIX `sh` on PATH, and the corresponding vcpkg libraries. Set
  `TECTONIC_DEP_BACKEND=vcpkg`, `VCPKG_ROOT`, and `VCPKGRS_TRIPLET`.

CI typesetting uses macOS. Linux and Windows native paper builds are not
currently CI acceptance targets.

```sh
just paper-setup
just paper-artifact-check
```

Setup discovers installed native libraries through the shared tooling before
installing the declared Cargo tools. Tectonic may download its TeX bundle on
the first build; that is a typesetting dependency, not scientific input. Figure
inputs are always the checked local snapshots; builds never fetch them or run
scientific experiments.

## Tooling checks and updates

Run `just check` during development and `just test` for the integration tests
under `tests/papers/`. For final validation, run `just ci`. It checks the lock,
Justfile, base toolchain, Actions pins, and allowlist first, then runs the
remaining checks, shared Semgrep fixtures, and tests in parallel.
Use `just --jobs 1 ci` for the same coverage in serial.
These commands use the root environment and can run without TeX.
`just markdown-check` checks every raw line against the 160-character limit,
including tables and URLs, then runs rumdl. It shares the Justfile's
`markdown_inputs` selection with `just fix` and `just typos-check`. Formatting
stays within the active documentation and tooling.

Run `just update` to upgrade uv through its installation owner, upgrade the
managed base tools, update Python dependencies, and audit the resulting
`uv.lock` with OSV. This can update the system installation of uv. A failure
stops the sequence and leaves completed steps in place for review.

For Python dependencies alone, use `just update-python-dependencies`. It runs
the locked, isolated research-repo-tools (RRT) updater against the `tooling`
entry in `dependency-sources.toml` and synchronizes the development and paper
groups. Run `just security-osv` to audit the lockfile separately.

Both toolchains inherit Python, its development tools, and the Rust channel
from the published RRT package. Keep the root `rust-toolchain.toml` as the
checked mirror. After a compiler change, run `just paper-setup` to provision
the optional TeX tools for the new compiler.

### Updating RRT and the Dependabot workflow

The updater verifies the published workflow commit on GitHub even when the
package is current. If anonymous API requests hit the rate limit, an
authenticated GitHub CLI session can supply the lookup credential for the
affected command. For example, run
`RRT_GITHUB_LOOKUP_TOKEN="$(gh auth token --hostname github.com)" just update-python-dependencies`.
For managed binary lookups, use `GH_TOKEN` with `just update-tools`.

When a release would change the reusable workflow, `just update` stops before
applying that change. Run `just shared-python-plan` and review the proposed
source, requirements, lockfile and workflow commit. Use the printed plan ID
with `just shared-python-update auto ID`. The ID applies only to the reviewed
inputs. Rerun `just update` to reconcile Rust and the remaining dependencies
and audit the final lock.

For recovery when the locked updater cannot run, use
`just shared-python-plan VERSION` and `just shared-python-update VERSION ID`.
This standalone bootstrap updates the package requirements, lockfile, Rust
channel and workflow. Align the `tooling` version in `dependency-sources.toml`
with that exact release before running `just update`.

Compare `just templates python-bootstrap.py` with `tooling/python-bootstrap.py`
and adopt any changes from the published template. The hosted Tooling
validation job runs `just shared-python-workflows-check` before `just ci`.
Run that online check separately to verify the release commit locally.
Then run `just fix`, `just check`, `just ci` and `just paper-artifact-check`.

### Managing installed tools

Use `just tools-check` to verify the base tools and `just tools-sync` to repair
missing installations. Both accept repeatable `--tool NAME` selections, as do
`just tools-export` and `just tools-run`. Use `just tools-sync-binaries` for
the release binaries alone. Preview base tool upgrades with
`just update-tools --dry-run` and uv upgrades with `just update-uv --dry-run`.
Omit `--dry-run` to apply the selected upgrade through its installation owner.

Preview shared cleanup with `just clean --dry-run`. Add `--keep-root PATH`
for each other repository sharing the tool store. Stop active writers before
running the same command without `--dry-run`. This removes obsolete managed
tools, stale reviews and retained coverage, then prunes the shared uv cache.
Use `just paper-clean` for generated paper output alone.

Cargo builds reuse compilation output by host and Rust version. To choose its
local directory, set `RESEARCH_REPO_TOOLS_CARGO_BUILD_HOME` to an absolute
path. Full CI jobs cache compilation output by OS, architecture, tool
declarations, and lockfile, then install and verify each declared tool.

## Commands

| Command | Effect |
| --- | --- |
| `just paper-artifact-check` | Run paper checks and compare the result with the retained reviewer PDF |
| `just paper-build` | Verify pinned figures, compile into `target/papers/delaunay-validation/`, normalize metadata, and reject unresolved references |
| `just paper-build-all` | Lint and compile every standalone TeX source and clean each generated build directory |
| `just paper-build-selected SOURCE...` | Lint and compile selected root-relative TeX sources and clean their output even on failure |
| `just paper-check` | Check TeX formatting/lint, compile, and check required PDF text and structure |
| `just paper-clean` | Remove only generated paper build output |
| `just paper-inputs-check` | Verify the pinned commit metadata, complete figure inventory, and SHA-256 hashes |
| `just paper-pdf-check` | Check the existing generated PDF without compiling |
| `just paper-refresh` | Run checks and deliberately replace the tracked reviewer PDF |
| `just paper-setup` | Install optional typesetting tools using the root environment |
| `just paper-tex-fmt` | Format the active TeX source |
| `just paper-tex-fmt-check` | Check active TeX formatting without edits |
| `just paper-tex-lint` | Lint the active TeX source with ChkTeX |

The source's explicit date supplies `SOURCE_DATE_EPOCH`. Shared PDF normalization
retains the original stable identity `papers/validation.tex` across the migration.
It normalizes volatile XMP identifiers and timestamps and PDF trailer IDs.
`paper-artifact-check` checks per-page text and geometry against the retained
reviewer copy. Inspect rendering separately before any deliberate refresh.

## Changed-paper CI

The Papers workflow runs on PRs and pushes to `main`. Selection uses exact Git
event revisions and the shared safe file inventory. A change anywhere within a
paper directory rebuilds that paper's standalone source variants. Changes to
explicit shared bibliographies also rebuild their consumers. Changes to the
paper toolchain, build scripts, or root Justfile rebuild all standalone TeX sources.

The `Changed paper builds` result is one of the
[required merge checks](SECURING.md#required-checks).

Manual workflow dispatch builds all available sources. PDF-only directories
have no source to compile. No scientific notebook is executed. The pilot keeps
its shared explicit date, normalization, and reviewer comparison. Legacy sources
with empty dates, `\\today`, or no date retain that author-owned source and use
the source commit timestamp for `SOURCE_DATE_EPOCH` during compile checks.

Selected legacy sources are checked with the installed ChkTeX using the shared
process runner. Findings are advisory and do not rewrite manuscript prose or
block builds. The pilot retains its existing ChkTeX suppressions and check.
Missing ChkTeX, unreadable inputs, and other operational failures still fail.
All selected builds report overfull/underfull horizontal and vertical boxes as
advisory layout diagnostics, including any available log from a failed compile.
Full diagnostics appear in the build log; GitHub Actions also receives a job
summary with counts and bounded details before generated logs are deleted.
Unresolved references/citations, duplicate labels, and bibliography errors
remain build failures.

All compiler writes go under `target/papers/`. The changed-paper command removes
each generated directory through a `finally` block, and the workflow runs
`just paper-clean` under `if: always()` as a final cleanup. Generated PDFs, logs,
and auxiliary files are not uploaded or committed. The granular pilot commands
retain local output temporarily for visual inspection; run `just paper-clean`
afterward.

## Updating pinned inputs

The [manuscript notes](../delaunay-validation/README.md) link to the exact
scientific source revision and provenance manifest. The copied figure files are
immutable build inputs from Delaunay; its notebook, renderer, scientific
contracts, and documentation assets remain canonical in that repository.

To update them deliberately:

1. Choose and record a full Delaunay commit SHA, its Cargo version, and the
   associated release tag and tag commit. Note when the revision is after a
   release; never describe an unreleased revision as that release's evidence.
2. Verify the chosen revision and scientific figures in Delaunay using that
   repository's own validation procedure. Do not run experiments from Papers.
3. Copy only the six required `docs/assets/validation/*.png` Git blobs from that
   revision into this manuscript's `figures/`. Update `inputs.toml` with each
   exact upstream path and SHA-256 digest and the source revision. Retain
   Delaunay's license and attribution. Review the changed images and metadata.
4. Run `just ci` and `just paper-artifact-check`. Inspect any changed text,
   geometry, references, and rendering. A deliberate manuscript revision may
   correctly fail comparison with the older reviewer copy; resolve the
   discrepancy before requesting a refresh.
5. When the reviewer refresh is authorized, run `just paper-refresh`, inspect
   that PDF, and rerun `just paper-artifact-check`. Commit source, input
   provenance, figure snapshots, and approved reviewer changes together.

No command automatically selects a newer software revision or updates hashes.
Initial manuscript/BibTeX/reviewer hashes in the manifest record migration
provenance; only the scientific figure hashes are immutable build constraints.

## Delaunay migration order

First verify this local build and the manual Papers CI build. Only then update
Delaunay's active manuscript links and remove its superseded paper sources,
paper-only tools, recipes, tests, and CI. Preserve its root Python environment,
scientific notebooks, canonical figures, historical v0.8.0 artifact guide,
immutable release records, and version-specific links. Historical evidence
continues to belong to the repository and revision that produced it.
