# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Regression tests for the standalone WSM system icon atlas."""

from __future__ import annotations

import importlib.util
import struct
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GENERATOR_PATH = ROOT / "ui" / "tools" / "gen_system_icons.py"
GENERATED_PATH = ROOT / "ui" / "src" / "vy_system_icons_data.inc"

SPEC = importlib.util.spec_from_file_location("wsm_system_icon_generator", GENERATOR_PATH)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError(f"cannot load system icon generator: {GENERATOR_PATH}")
generator = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(generator)


class SystemIconGeneratorTests(unittest.TestCase):
    def test_checked_in_pascal_table_matches_generator(self) -> None:
        expected = generator.render_source(generator.build_icons())
        actual = GENERATED_PATH.read_text(encoding="utf-8")
        self.assertEqual(generator.extract_masks(actual), generator.extract_masks(expected))
        self.assertEqual(len(generator.extract_masks(actual)), 32 * 32)

    def test_catalog_has_32_named_unique_icons(self) -> None:
        items = generator.build_icons()
        self.assertEqual(len(generator.ICONS), 32)
        self.assertEqual(len(items), 32)
        names = [name for name, _ in items]
        self.assertEqual(len(names), len(set(names)))
        self.assertEqual(names[0], "Домівка")
        self.assertEqual(names[-1], "Камера")

    def test_every_icon_is_a_nonempty_32_by_32_one_bit_mask(self) -> None:
        for name, rows in generator.build_icons():
            with self.subTest(icon=name):
                self.assertEqual(len(rows), generator.N)
                for row in rows:
                    self.assertEqual(len(row), generator.N)
                    self.assertLessEqual(set(row), {"#", ".", " "})
                self.assertTrue(any("#" in row for row in rows))

    def test_every_icon_has_transparent_margin(self) -> None:
        for name, rows in generator.build_icons():
            with self.subTest(icon=name):
                self.assertTrue(all(rows[0][x] == " " for x in range(generator.N)))
                self.assertTrue(all(rows[-1][x] == " " for x in range(generator.N)))
                self.assertTrue(all(row[0] == " " and row[-1] == " " for row in rows))

    def test_png_preview_is_a_valid_32_icon_atlas(self) -> None:
        items = generator.build_icons()
        with tempfile.TemporaryDirectory() as directory:
            preview = Path(directory) / "system-icons.png"
            generator.write_preview(preview, items)
            payload = preview.read_bytes()
        self.assertTrue(payload.startswith(b"\x89PNG\r\n\x1a\n"))
        width, height = struct.unpack(">II", payload[16:24])
        columns = 8
        rows = (len(items) + columns - 1) // columns
        self.assertEqual(width, columns * (generator.N + 2) * 5)
        self.assertEqual(height, rows * (generator.N + 2) * 5)

    def test_check_mode_does_not_repair_stale_data(self) -> None:
        expected = generator.render_source(generator.build_icons())
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "vy_system_icons_data.inc"
            original = generator.OUTPUT
            try:
                generator.OUTPUT = output
                output.write_text(expected, encoding="utf-8")
                self.assertEqual(generator.main(["--check"]), 0)
                stale = expected.replace("$00000000", "$00000001", 1)
                output.write_text(stale, encoding="utf-8")
                self.assertEqual(generator.main(["--check"]), 1)
                self.assertEqual(output.read_text(encoding="utf-8"), stale)
            finally:
                generator.OUTPUT = original

    def test_check_mode_fails_when_generated_data_is_missing(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "missing.inc"
            original = generator.OUTPUT
            try:
                generator.OUTPUT = output
                self.assertEqual(generator.main(["--check"]), 1)
                self.assertFalse(output.exists())
            finally:
                generator.OUTPUT = original


if __name__ == "__main__":
    unittest.main()
