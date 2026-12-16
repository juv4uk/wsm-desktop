# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The WASI job must be unable to report a green run when nothing was proved."""

from __future__ import annotations

import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "wasi-smoke.yml"


class WorkflowTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WORKFLOW.read_text(encoding="utf-8")
        self.data = yaml.safe_load(self.text)
        self.steps = self.data["jobs"]["witness"]["steps"]

    def step(self, needle: str) -> dict:
        for item in self.steps:
            if needle in (item.get("name") or ""):
                return item
        raise AssertionError(f"no step matching {needle!r}")

    def test_it_parses(self) -> None:
        self.assertIn("witness", self.data["jobs"])

    def test_a_missing_compiler_is_an_error_not_a_pass(self) -> None:
        """A check that did not run proves nothing."""
        step = self.step("відсутність")
        self.assertIn("::error::", step["run"])
        self.assertIn("not-run", step["run"])

    def test_the_summary_says_it_is_not_a_pass(self) -> None:
        step = self.step("відсутність")
        self.assertIn("не** прохід", step["run"])

    def test_building_only_happens_when_the_compiler_exists(self) -> None:
        step = self.step("Зібрати модулі")
        self.assertIn("present == 'true'", str(step.get("if", "")))

    def test_the_witness_only_runs_when_the_compiler_exists(self) -> None:
        step = self.step("перший smoke")
        self.assertIn("present == 'true'", str(step.get("if", "")))

    def test_an_absent_runtime_is_an_error(self) -> None:
        step = self.step("перший smoke")
        self.assertIn("wasmtime is not installed", step["run"])

    def test_the_runtime_version_is_named(self) -> None:
        self.assertIn("51.0.0", self.text)

    def test_witness_path_is_native_pascal_and_pinned_runtime(self) -> None:
        self.assertIn("tools/pascal/wsm_wasi_witness.pas", self.text)
        self.assertNotIn("python3", self.text)
        makefile = (ROOT / "tools" / "pascal" / "Makefile").read_text(encoding="utf-8")
        self.assertIn("./wsm-wasi-witness", makefile)
        self.assertNotIn("python3 ../../scripts/wasi_smoke.py", makefile)
        self.assertIn('"wasmtime 51.0.0"*', self.text)

    def test_it_never_downloads_an_unpinned_archive(self) -> None:
        """Naming a version and then fetching 'latest' would defeat the naming."""
        self.assertNotIn("latest", self.text.lower())

    def test_it_can_write_the_failure_comment(self) -> None:
        """A red job with no readable cause is the thing the policy forbids."""
        self.assertEqual(self.data["permissions"], {"contents": "write"})


if __name__ == "__main__":
    unittest.main()
