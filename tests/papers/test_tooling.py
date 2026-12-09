"""Consumer contracts for the published supplier and the changed-paper gate."""

import subprocess
import tomllib
from importlib.metadata import version
from pathlib import Path

import pytest
import yaml

ROOT = Path(__file__).resolve().parents[2]


def test_update_uses_locked_supplier_and_restores_paper_environment() -> None:
    preview = subprocess.run(["just", "--dry-run", "update"], cwd=ROOT, check=True, capture_output=True, text=True, timeout=10)
    assert preview.stderr.splitlines() == [
        "uv run --isolated --locked --only-group tooling research-repo-tools deps update-python --all-projects --adopt-supplier tooling",
        "uv sync --locked --managed-python --group dev --group papers",
    ]
    policy = tomllib.loads((ROOT / "dependency-sources.toml").read_text())
    source = policy["sources"]["tooling"]
    assert policy["projects"][source["project"]]["directory"] == "."
    package = source["package"]
    assert package == "research-repo-tools"
    assert source["version"] == version(package)
    groups = tomllib.loads((ROOT / "pyproject.toml").read_text())["dependency-groups"]
    for group, extras in (("tooling", "python-tools"), ("papers", "papers,python-tools")):
        assert f"{package}[{extras}]=={source['version']}" in groups[group]
    lock = tomllib.loads((ROOT / "uv.lock").read_text())
    (supplier,) = (entry for entry in lock["package"] if entry["name"] == package)
    assert supplier["version"] == source["version"]
    assert supplier["source"] == {"registry": "https://pypi.org/simple"}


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
