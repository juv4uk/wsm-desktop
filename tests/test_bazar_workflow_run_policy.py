# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Bazar verification runs must survive unrelated pushes to the system build."""

from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "bazar.yml"
SYSTEM_WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"


def _text() -> str:
    return WORKFLOW.read_text(encoding="utf-8")


class BazarJobPolicy(unittest.TestCase):
    def test_workflow_exists(self) -> None:
        self.assertTrue(WORKFLOW.is_file(), "Bazar workflow відсутній")

    def test_bazar_job_is_independent_and_not_cancelled_by_new_pushes(self) -> None:
        text = _text()
        self.assertIn("name: Bazar", text)
        self.assertIn("jobs:\n  bazar:", text)
        self.assertIn("Build and test Bazar with FPC 3.2.2", text)
        self.assertIn("cancel-in-progress: false", text)
        self.assertIn("group: bazar-${{ github.event.pull_request.number || github.ref }}-${{ github.sha }}", text)
        self.assertIn("make -C tools/pascal bazar", text)
        self.assertIn("tools/pascal/bazar test", text)
        self.assertIn("tools/pascal/bazar narinfo-test", text)
        self.assertIn("make -C ui build/packages-selftest", text)
        self.assertNotIn("apt-get install -y guix", text)
        self.assertNotIn("guix time-machine", text)

    def test_shared_ui_changes_trigger_the_package_window_regression(self) -> None:
        text = _text()
        self.assertEqual(text.count('      - "ui/src/**"'), 2)
        self.assertIn("make -C ui build/packages-selftest", text)

    def test_pull_requests_use_exact_head_in_non_cancellable_bazar_workflow(self) -> None:
        text = _text()
        self.assertIn("\\n  pull_request:\\n    paths:\\n", text)
        self.assertIn("ref: ${{ github.event.pull_request.head.sha || github.sha }}", text)
        self.assertIn(
            "group: bazar-${{ github.event.pull_request.number || github.ref }}-${{ github.sha }}",
            text,
        )
        self.assertIn("cancel-in-progress: false", text)

        system = SYSTEM_WORKFLOW.read_text(encoding="utf-8")
        jobs = system.split("\\njobs:\\n", 1)[1]
        self.assertNotIn("\\n  bazar:\\n", jobs)
        self.assertIn("cancel-in-progress: true", system)

    def test_existing_fpc_workflow_triggers_bazar_pr_checks_for_package_inputs(self) -> None:
        system = SYSTEM_WORKFLOW.read_text(encoding="utf-8")
        for path in (
            ".github/workflows/bazar.yml",
            "tests/test_bazar_workflow_run_policy.py",
            "ui/Makefile",
        ):
            with self.subTest(path=path):
                self.assertEqual(system.count(f'      - "{path}"'), 2)

    def test_bazar_workflow_runs_on_main_push_and_pull_request_events(self) -> None:
        text = _text()
        self.assertIn("  push:\\n", text)
        self.assertIn("  pull_request:\\n    paths:\\n", text)
        self.assertIn("cancel-in-progress: false", text)
        self.assertIn("ref: ${{ github.event.pull_request.head.sha || github.sha }}", text)

if __name__ == "__main__":
    unittest.main()
