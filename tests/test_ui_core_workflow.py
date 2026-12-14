# SPDX-License-Identifier: LicenseRef-Volnist
"""Keep the UI-core workflow's FPC working directories and paths coherent."""

from __future__ import annotations

import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "ui-core.yml"


class UiCoreWorkflowPathTests(unittest.TestCase):
    def setUp(self) -> None:
        self.data = yaml.safe_load(WORKFLOW.read_text(encoding="utf-8"))
        self.steps = self.data["jobs"]["ui"]["steps"]

    def step(self, name: str) -> dict:
        for step in self.steps:
            if step.get("name") == name:
                return step
        raise AssertionError(f"workflow step not found: {name}")

    def test_initial_build_places_the_binary_and_units_in_ui_build(self) -> None:
        build = self.step("Build the UI core")
        self.assertEqual(build["working-directory"], "ui/src")
        self.assertIn("mkdir -p ../build", build["run"])
        self.assertIn("-FU../build", build["run"])
        self.assertIn("-o../build/vyshnia-m0", build["run"])

    def test_selftests_use_repository_root_relative_ui_paths(self) -> None:
        step = self.step("Self-test and golden frames")
        self.assertIsNone(step.get("working-directory"))
        run = step["run"]
        for path in (
            "ui/src/vy_install_selftest.lpr",
            "ui/tests/vy_install_hw_selftest.lpr",
            "ui/tests/wsm_install_steps_selftest.lpr",
            "ui/build/install-selftest",
            "ui/build/install-hw-selftest",
            "ui/build/install-steps-selftest",
        ):
            with self.subTest(path=path):
                self.assertIn(path, run)
        self.assertEqual(run.count("-FUui/build"), 3)
        self.assertEqual(run.count("-Fuui/src"), 3)
        self.assertNotIn("-FU../build", run)
        self.assertNotIn("-Fu./src", run)
        self.assertNotIn("-o../build", run)

    def test_python_unittests_still_run_from_the_repository_root(self) -> None:
        step = self.step("Self-test and golden frames")
        self.assertIn(
            "python -m unittest tests.test_ui_m0 tests.test_ui_font -v",
            step["run"],
        )


if __name__ == "__main__":
    unittest.main()
