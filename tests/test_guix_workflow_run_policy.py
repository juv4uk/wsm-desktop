# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Політика збереження прогонів оцінки Guix-профілів (#929).

Скасований прогін не є доказом. Якщо workflow скасовує попередній
прогін тієї самої групи, ми втрачаємо доказ і не можемо сказати, чи
профіль оцінювався.
"""

from pathlib import Path
import unittest

WORKFLOW = Path(".github/workflows/guix-profile-evaluation.yml")


def _text() -> str:
    return WORKFLOW.read_text(encoding="utf-8")


class RunPreservationPolicy(unittest.TestCase):
    def test_workflow_exists(self):
        self.assertTrue(WORKFLOW.is_file(), "workflow оцінки Guix-профілів відсутній")

    def test_concurrency_block_present(self):
        self.assertIn("concurrency:", _text(), "немає блоку concurrency")

    def test_does_not_cancel_in_progress(self):
        """Регресія: cancel-in-progress: true знищує доказ попереднього прогону."""
        text = _text()
        self.assertNotIn(
            "cancel-in-progress: true",
            text,
            "workflow не має скасовувати попередні прогони — скасований прогін не доказ",
        )
        self.assertIn("cancel-in-progress: false", text)


if __name__ == "__main__":
    unittest.main()
