# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Reference tests for deterministic desktop icon art; runner generation is FPC-native."""

from __future__ import annotations

import importlib.util
import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
GENERATOR_PATH = ROOT / "ui" / "tools" / "gen_icons.py"
GENERATED_PATH = ROOT / "ui" / "src" / "vy_icons_data.inc"

SPEC = importlib.util.spec_from_file_location("wsm_icon_generator", GENERATOR_PATH)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError(f"cannot load icon generator: {GENERATOR_PATH}")
generator = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(generator)


def generated_source():
    flat, mixed = generator.build_art_sets()
    return generator.render_source(flat, mixed), flat, mixed


class IconGeneratorTests(unittest.TestCase):
    def test_checked_in_pascal_tables_match_the_generator(self) -> None:
        expected, _, _ = generated_source()
        actual = GENERATED_PATH.read_text(encoding="utf-8")
        self.assertEqual(actual, expected, "compare the FPC generator output")

    def test_generation_is_deterministic(self) -> None:
        first, _, _ = generated_source()
        second, _, _ = generated_source()
        self.assertEqual(first, second)

    def test_both_icon_sets_have_seven_valid_32_by_32_images(self) -> None:
        _, flat, mixed = generated_source()
        self.assertEqual(len(generator.ICONS), 7)
        self.assertEqual(len(flat), 7)
        self.assertEqual(len(mixed), 7)
        for style, icons in (("flat", flat), ("mixed", mixed)):
            with self.subTest(style=style):
                for name, rows in icons:
                    with self.subTest(icon=name):
                        self.assertEqual(len(rows), generator.N)
                        for row in rows:
                            self.assertEqual(len(row), generator.N)
                            self.assertLessEqual(set(row), {"#", ".", " "})

    def test_only_volume_icons_change_in_the_mixed_set(self) -> None:
        _, flat, mixed = generated_source()
        expected_volume = {"Налаштування", "Зерно", "Вишня"}
        self.assertEqual(set(generator.VOLUMETRIC_DITHER), expected_volume)
        for (flat_name, flat_rows), (mixed_name, mixed_rows) in zip(flat, mixed):
            self.assertEqual(flat_name, mixed_name)
            with self.subTest(icon=flat_name):
                if flat_name in expected_volume:
                    self.assertNotEqual(flat_rows, mixed_rows)
                else:
                    self.assertEqual(flat_rows, mixed_rows)

    def test_pascal_mask_matches_the_volume_policy(self) -> None:
        source, flat, _ = generated_source()
        expected = [name in generator.VOLUMETRIC_DITHER for name, _ in flat]
        self.assertIn(
            "IconDitherEnabled: array[0..6] of Boolean = (" +
            ", ".join("True" if value else "False" for value in expected) + ");",
            source,
        )

    def test_check_mode_does_not_overwrite_a_stale_file(self) -> None:
        expected, _, _ = generated_source()
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "vy_icons_data.inc"
            with patch.object(generator, "OUTPUT_FILE", output):
                output.write_text(expected, encoding="utf-8")
                self.assertEqual(generator.main(["--check"]), 0)
                self.assertEqual(output.read_text(encoding="utf-8"), expected)

                stale = expected + "{ manual edit }\n"
                output.write_text(stale, encoding="utf-8")
                self.assertEqual(generator.main(["--check"]), 1)
                self.assertEqual(output.read_text(encoding="utf-8"), stale)

    def test_check_mode_fails_when_the_generated_file_is_missing(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "missing.inc"
            with patch.object(generator, "OUTPUT_FILE", output):
                self.assertEqual(generator.main(["--check"]), 1)
                self.assertFalse(output.exists())

    def test_preview_is_a_valid_png_of_both_icon_sets(self) -> None:
        _, flat, mixed = generated_source()
        with tempfile.TemporaryDirectory() as directory:
            preview = Path(directory) / "icons.png"
            generator.write_preview(preview, flat, mixed)
            payload = preview.read_bytes()
        self.assertTrue(payload.startswith(b"\x89PNG\r\n\x1a\n"))
        width, height = struct.unpack(">II", payload[16:24])
        self.assertEqual(width, (generator.N + 2) * len(flat) * 4)
        self.assertEqual(height, (generator.N + 2) * 4 * 2)


if __name__ == "__main__":
    unittest.main()
