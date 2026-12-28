"""Regression checks for the declared Python floor in Windows CI."""

import os
import re
import sys
import unittest
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[1]
REQUIRES_PYTHON_PATTERN = re.compile(
    r'(?m)^requires-python\s*=\s*["\']>=([0-9]+\.[0-9]+)'
)


def read_python_floor(path: Path) -> str:
    """Return the declared >= major.minor floor from a project or lock file."""
    content = path.read_text(encoding="utf-8")
    match = REQUIRES_PYTHON_PATTERN.search(content)
    if match is None:
        raise AssertionError(f"No simple Python lower bound found in {path}.")
    return match.group(1)


def read_windows_matrix_versions(workflow: str) -> list[str]:
    """Read the inline Python-version matrix without adding a YAML dependency."""
    match = re.search(
        r"(?m)^        python-version:\s*\[([^\]]+)\]\s*$", workflow
    )
    if match is None:
        return []
    return re.findall(r"[\"']([0-9]+\.[0-9]+)[\"']", match.group(1))


class WindowsPythonCompatibilityTests(unittest.TestCase):
    def setUp(self) -> None:
        workflow_path = PROJECT_ROOT / ".github" / "workflows" / "windows-ci.yml"
        self.workflow = workflow_path.read_text(encoding="utf-8")

    def test_manifest_lower_bound_matches_uv_lock(self) -> None:
        manifest_floor = read_python_floor(PROJECT_ROOT / "pyproject.toml")
        lock_floor = read_python_floor(PROJECT_ROOT / "uv.lock")

        self.assertEqual(manifest_floor, lock_floor)

    def test_windows_matrix_covers_manifest_floor_and_python_311(self) -> None:
        manifest_floor = read_python_floor(PROJECT_ROOT / "pyproject.toml")
        matrix_versions = read_windows_matrix_versions(self.workflow)

        self.assertIn(manifest_floor, matrix_versions)
        self.assertIn("3.11", matrix_versions)

    def test_locked_uv_commands_use_the_matrix_interpreter(self) -> None:
        self.assertIn(
            'python-version: "${{ matrix.python-version }}"', self.workflow
        )
        self.assertIn(
            "uv sync --locked --no-install-project --python $env:CI_PYTHON_VERSION",
            self.workflow,
        )
        self.assertIn(
            "uv run --locked --no-sync --python $env:CI_PYTHON_VERSION "
            "python -m unittest discover -s tests -v",
            self.workflow,
        )
        for suite in (
            "test_prepare",
            "test_train_checkpoint",
            "test_train_autotune",
            "test_optimized_validation",
            "test_windows_python_compatibility",
        ):
            self.assertIn(f"'{suite}'", self.workflow)

    def test_ci_runtime_matches_selected_matrix_interpreter(self) -> None:
        matrix_versions = read_windows_matrix_versions(self.workflow)
        running_version = f"{sys.version_info.major}.{sys.version_info.minor}"
        selected_version = os.environ.get("CI_PYTHON_VERSION")

        if selected_version:
            self.assertIn(selected_version, matrix_versions)
            self.assertEqual(selected_version, running_version)
        else:
            self.assertIn(running_version, matrix_versions)


if __name__ == "__main__":
    unittest.main()
