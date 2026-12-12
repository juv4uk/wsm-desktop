# SPDX-License-Identifier: LicenseRef-Volnist
"""Regression tests for the fast CI workflow's fail-closed checks and queue policy."""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "fast-ci.yml"


def workflow_document() -> dict:
    return yaml.load(WORKFLOW.read_text(encoding="utf-8"), Loader=yaml.BaseLoader)


def step_script(document: dict, name: str) -> str:
    steps = document["jobs"]["fast"]["steps"]
    for step in steps:
        if step.get("name") == name:
            return str(step.get("run", ""))
    raise AssertionError(f"workflow step not found: {name}")


def retains_pending_runs(concurrency: dict) -> bool:
    return (
        bool(concurrency.get("group"))
        and concurrency.get("queue") == "max"
        and concurrency.get("cancel-in-progress") == "false"
    )


class FastCiWorkflowTests(unittest.TestCase):
    def test_python_compile_is_fatal_and_covers_all_owned_python_trees(self) -> None:
        script = step_script(workflow_document(), "Синтаксис Python")
        self.assertIn("python3 -m compileall -q scripts tests wsm", script)
        self.assertNotIn("|| true", script)
        self.assertNotIn("compileall -q scripts tests\n", script)

    def test_compile_command_rejects_invalid_python_under_wsm(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for name in ("scripts", "tests", "wsm"):
                (root / name).mkdir()
            (root / "scripts" / "valid.py").write_text("VALUE = 1\n", encoding="utf-8")
            (root / "tests" / "valid.py").write_text("VALUE = 2\n", encoding="utf-8")
            (root / "wsm" / "invalid.py").write_text("def broken(:\n", encoding="utf-8")

            result = subprocess.run(
                [sys.executable, "-m", "compileall", "-q", "scripts", "tests", "wsm"],
                cwd=root,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_conflict_scan_waits_for_grep_and_checks_its_exit_status(self) -> None:
        script = step_script(workflow_document(), "Немає conflict-маркерів")
        self.assertIn("if grep -rnE", script)
        self.assertIn('>"$CONFLICTS"', script.replace(" ", ""))
        self.assertIn("GREP_STATUS=$?", script)
        self.assertIn('[[ "$GREP_STATUS" -ne 1 ]]', script)
        self.assertNotIn("| head", script)

    def test_conflict_scan_detects_large_match_sets(self) -> None:
        script = step_script(workflow_document(), "Немає conflict-маркерів")
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for index in range(200):
                (root / f"conflict-{index:03}.py").write_text(
                    "<<<<<<< HEAD\n=======\n>>>>>>> incoming\n",
                    encoding="utf-8",
                )
            result = subprocess.run(
                ["bash", "-e", "-u", "-o", "pipefail", "-c", script],
                cwd=root,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("FAIL: знайдено conflict-маркери", result.stdout)

    def test_conflict_scan_accepts_a_clean_temporary_tree(self) -> None:
        script = step_script(workflow_document(), "Немає conflict-маркерів")
        with tempfile.TemporaryDirectory() as directory:
            result = subprocess.run(
                ["bash", "-e", "-u", "-o", "pipefail", "-c", script],
                cwd=directory,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("OK: conflict-маркерів немає", result.stdout)

    def test_fast_ci_queue_retains_pending_runs(self) -> None:
        self.assertTrue(retains_pending_runs(workflow_document()["concurrency"]))

    def test_default_single_pending_queue_is_rejected(self) -> None:
        fixture = {"group": "fast-ci-main", "cancel-in-progress": "false"}
        self.assertFalse(retains_pending_runs(fixture))

    def test_active_run_cancellation_is_rejected(self) -> None:
        fixture = {
            "group": "fast-ci-main",
            "queue": "max",
            "cancel-in-progress": "true",
        }
        self.assertFalse(retains_pending_runs(fixture))


if __name__ == "__main__":
    unittest.main()
