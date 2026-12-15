# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The dithered desktop icon set shades only genuinely volumetric glyphs."""

from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GENERATOR_PATH = ROOT / "ui" / "tools" / "gen_icons.py"
GENERATED_PATH = ROOT / "ui" / "src" / "vy_icons_data.inc"
SPEC = importlib.util.spec_from_file_location("wsm_gen_icons", GENERATOR_PATH)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError(f"cannot load icon generator: {GENERATOR_PATH}")
GENERATOR = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GENERATOR)


class IconDitherPolicyTests(unittest.TestCase):
    def setUp(self) -> None:
        self.flat, self.mixed = GENERATOR.build_art_sets()
        self.flat_by_name = dict(self.flat)
        self.mixed_by_name = dict(self.mixed)

    def test_only_volumetric_icons_are_in_the_dither_policy(self) -> None:
        self.assertEqual(
            set(GENERATOR.VOLUMETRIC_DITHER),
            {"Налаштування", "Зерно", "Вишня"},
        )

    def test_flat_icons_are_pixel_identical_in_both_modes(self) -> None:
        expected_flat = {"Командер", "Диспетчер", "Щиток", "Інсталятор"}
        self.assertEqual(set(self.flat_by_name) - set(GENERATOR.VOLUMETRIC_DITHER), expected_flat)
        for name in sorted(expected_flat):
            with self.subTest(icon=name):
                self.assertEqual(self.mixed_by_name[name], self.flat_by_name[name])

    def test_volumetric_icons_use_the_shaded_render(self) -> None:
        for name in sorted(GENERATOR.VOLUMETRIC_DITHER):
            with self.subTest(icon=name):
                self.assertNotEqual(self.mixed_by_name[name], self.flat_by_name[name])

    def test_generated_pascal_include_matches_the_generator(self) -> None:
        expected = GENERATOR.render_source(self.flat, self.mixed)
        actual = GENERATED_PATH.read_text(encoding="utf-8")
        self.assertEqual(actual, expected)

    def test_all_generated_icons_remain_32_by_32_and_monochrome(self) -> None:
        allowed = {"#", ".", " "}
        self.assertEqual([name for name, _ in self.flat], [name for name, _ in self.mixed])
        for mode_name, mode in (("flat", self.flat), ("mixed", self.mixed)):
            for icon_name, rows in mode:
                with self.subTest(mode=mode_name, icon=icon_name):
                    self.assertEqual(len(rows), GENERATOR.N)
                    for row in rows:
                        self.assertEqual(len(row), GENERATOR.N)
                        self.assertLessEqual(set(row), allowed)


if __name__ == "__main__":
    unittest.main()
