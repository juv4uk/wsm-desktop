# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Regression tests for the desktop icon style classifier."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "ui" / "tools"))

import gen_icons  # noqa: E402


class IconDitherClassificationTests(unittest.TestCase):
    def test_only_volume_bearing_icons_are_dithered(self) -> None:
        expected = {
            1: "Налаштування",
            3: "Зерно",
            6: "Вишня",
        }
        actual = {
            index: gen_icons.ICONS[index][0]
            for index in gen_icons.DITHER
        }
        self.assertEqual(actual, expected)

    def test_flat_and_linear_icons_keep_identical_pixels(self) -> None:
        flat, mixed = gen_icons.art_sets()
        self.assertEqual([name for name, _ in flat], [name for name, _ in mixed])

        for index, ((name, flat_rows), (_, mixed_rows)) in enumerate(zip(flat, mixed)):
            with self.subTest(icon=name):
                if index in gen_icons.DITHER:
                    self.assertNotEqual(mixed_rows, flat_rows)
                else:
                    self.assertEqual(mixed_rows, flat_rows)

    def test_all_variants_are_valid_32_by_32_pixel_art(self) -> None:
        flat, mixed = gen_icons.art_sets()
        for variant_name, icons in (("flat", flat), ("mixed", mixed)):
            for name, rows in icons:
                with self.subTest(variant=variant_name, icon=name):
                    self.assertEqual(len(rows), gen_icons.N)
                    self.assertTrue(all(len(row) == gen_icons.N for row in rows))
                    self.assertTrue(all(set(row) <= {"#", ".", " "} for row in rows))


if __name__ == "__main__":
    unittest.main()
