# SPDX-License-Identifier: LicenseRef-Volnist
"""Нумерація частин ISO мусить починатись з нуля.

`split -d -a 3` у release-minimal-live.yml створює part000, part001, ...
Якщо reassemble-iso.sh починає з part001, перша частина губиться і
склеєний образ не збігається за хешем.
"""

from pathlib import Path
import re
import unittest

SCRIPT = Path("scripts/reassemble-iso.sh")


class PartNumbering(unittest.TestCase):
    def test_script_exists(self) -> None:
        self.assertTrue(SCRIPT.is_file(), "scripts/reassemble-iso.sh відсутній")

    def test_numbering_starts_at_zero(self) -> None:
        text = SCRIPT.read_text(encoding="utf-8")
        match = re.search(r"^n=(\d+)$", text, re.M)
        self.assertIsNotNone(match, "не знайдено початкового n=")
        self.assertEqual(
            match.group(1),
            "0",
            "нумерація мусить починатись з 0: split -d -a 3 дає part000",
        )


if __name__ == "__main__":
    unittest.main()
