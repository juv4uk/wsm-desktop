# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Політика збереження прогонів Bazar.

Скасований прогін не є доказом. Кожен прогін перевіряє конкретний exact HEAD,
тому нові push не повинні приховувати незавершені результати попередніх.
"""

from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "bazar.yml"


def _text() -> str:
    return WORKFLOW.read_text(encoding="utf-8")


class BazarRunPreservationPolicy(unittest.TestCase):
    def test_workflow_exists(self) -> None:
        self.assertTrue(WORKFLOW.is_file(), "Bazar workflow відсутній")

    def test_bazar_job_is_fpc_native(self) -> None:
        text = _text()
        self.assertIn("name: Bazar", text)
        self.assertIn("jobs:\n  bazar:", text)
        self.assertIn("Build and test Bazar with FPC 3.2.2", text)
        self.assertIn("make -C tools/pascal bazar", text)
        self.assertIn("tools/pascal/bazar test", text)
        self.assertIn("make -C ui build/packages-selftest", text)
        self.assertNotIn("apt-get install -y guix", text)
        self.assertNotIn("guix time-machine", text)

    def test_concurrency_block_present(self) -> None:
        self.assertIn("concurrency:", _text(), "немає блоку concurrency")

    def test_does_not_cancel_in_progress(self) -> None:
        """Скасований прогін не є доказом перевірки Bazar."""
        self.assertIn("cancel-in-progress: false", _text())


if __name__ == "__main__":
    unittest.main()
