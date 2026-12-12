# SPDX-License-Identifier: LicenseRef-Volnist
"""Regression tests for the fast CI workflow's fail-closed checks and queue policy."""

from __future__ import annotations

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

    def test_conflict_scan_waits_for_grep_and_checks_its_exit_status(self) -> None:
        script = step_script(workflow_document(), "Немає conflict-маркерів")
        self.assertIn('if grep -rnE', script)
        self.assertIn('>"$CONFLICTS"', script.replace(" ", ""))
        self.assertIn("GREP_STATUS=$?", script)
        self.assertIn('[[ "$GREP_STATUS" -ne 1 ]]', script)
        self.assertNotIn("| head", script)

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
