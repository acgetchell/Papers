"""Consumer contracts for the published supplier and the changed-paper gate."""

import subprocess
import tomllib
from importlib.metadata import version
from pathlib import Path

import pytest
import yaml
from research_repo_tools.config import load
from research_repo_tools.workflow_uses import references, version_comment

ROOT = Path(__file__).resolve().parents[2]


def test_update_upgrades_tools_and_audits_the_synchronized_lock() -> None:
    preview = subprocess.run(["just", "--dry-run", "update"], cwd=ROOT, check=True, capture_output=True, text=True, timeout=10)
    assert preview.stderr.splitlines() == [
        'uv run --no-config --no-sync --no-python-downloads research-repo-tools deps update-uv "$@"',
        'uv run --locked --no-sync --no-python-downloads research-repo-tools toolchain upgrade "$@"',
        "uv run --isolated --locked --only-group tooling research-repo-tools deps update-python --all-projects --adopt-supplier tooling",
        "uv sync --locked --managed-python --group dev --group papers",
        "uv run --locked --no-sync --no-python-downloads research-repo-tools security osv uv.lock",
    ]


def test_supplier_matches_the_environment_and_lock() -> None:
    policy = tomllib.loads((ROOT / "dependency-sources.toml").read_text())
    source = policy["sources"]["tooling"]
    assert policy["projects"][source["project"]]["directory"] == "."
    package = source["package"]
    assert package == "research-repo-tools"
    assert source["version"] == version(package)
    groups = tomllib.loads((ROOT / "pyproject.toml").read_text())["dependency-groups"]
    for group, extras in (("dev", "python-tools,semgrep"), ("papers", "papers,python-tools"), ("tooling", "python-tools")):
        assert f"{package}[{extras}]=={source['version']}" in groups[group]
    lock = tomllib.loads((ROOT / "uv.lock").read_text())
    (supplier,) = (entry for entry in lock["package"] if entry["name"] == package)
    assert supplier["version"] == source["version"]
    assert supplier["source"] == {"registry": "https://pypi.org/simple"}


def test_ci_verifies_the_published_supplier_workflow() -> None:
    """Require release verification in hosted CI while keeping local validation offline."""
    ci = yaml.safe_load((ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8"))
    steps = ci["jobs"]["tooling"]["steps"]
    (verify,) = (step for step in steps if step.get("run") == "just shared-python-workflows-check")
    assert "if" not in verify and not verify.get("continue-on-error")
    assert verify["env"]["RRT_GITHUB_LOOKUP_TOKEN"] == "${{ github.token }}"
    preview = subprocess.run(["just", "--dry-run", "ci"], cwd=ROOT, check=True, capture_output=True, text=True, timeout=10)
    assert "supplier-workflows-check" not in preview.stderr


def test_dependabot_workflow_follows_the_installed_supplier() -> None:
    """Check the caller offline. Hosted CI also verifies the release commit online."""
    (caller,) = load(root=ROOT).toolchain.supplier_workflows
    assert caller.path == ".github/workflows/dependabot-auto-merge.yml"
    assert caller.reusable == "dependabot-approve.yml"
    path = ROOT / caller.path
    text = path.read_text(encoding="utf-8")
    (use,) = (item for item in references(path, text) if item.context == f"jobs.{caller.job}.uses")
    assert use.external is not None
    assert use.external.action == f"acgetchell/research-repo-tools/.github/workflows/{caller.reusable}"
    assert version_comment(use, text)[2] == f"v{version('research-repo-tools')}"

    updates = yaml.safe_load((ROOT / ".github/dependabot.yml").read_text(encoding="utf-8"))["updates"]
    (actions,) = (entry for entry in updates if entry["package-ecosystem"] == "github-actions")
    assert use.external.action in {rule["dependency-name"] for rule in actions["ignore"]}


@pytest.mark.parametrize(
    ("selected", "compiled", "sources", "success"),
    [
        ("success", "success", '["paper.tex"]', True),
        ("success", "skipped", "[]", True),
        ("success", "skipped", '["paper.tex"]', False),
        ("success", "cancelled", '["paper.tex"]', False),
        ("success", "failure", '["paper.tex"]', False),
        ("success", "skipped", "", False),
        ("failure", "skipped", "[]", False),
    ],
)
def test_changed_paper_result(selected: str, compiled: str, sources: str, success: bool) -> None:
    workflow = yaml.safe_load((ROOT / ".github/workflows/papers.yml").read_text())
    (step,) = workflow["jobs"]["result"]["steps"]
    result = subprocess.run(
        ["bash", "-e", "-c", step["run"]],
        env={"SELECT_RESULT": selected, "BUILD_RESULT": compiled, "SOURCES": sources},
        check=False,
        timeout=10,
    )
    assert (result.returncode == 0) == success
