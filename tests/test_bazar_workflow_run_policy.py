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

    def test_bazar_does_not_share_the_cancellable_system_workflow(self) -> None:
        system = SYSTEM_WORKFLOW.read_text(encoding="utf-8")
        self.assertNotIn("\n  bazar:\n", system)
        self.assertIn("cancel-in-progress: true", system)


if __name__ == "__main__":
    unittest.main()
