# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Regression tests for the generated desktop icon source and check mode."""

from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
GENERATOR_PATH = ROOT / "ui" / "tools" / "gen_icons.py"

SPEC = importlib.util.spec_from_file_location("wsm_icon_generator", GENERATOR_PATH)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError(f"cannot load icon generator: {GENERATOR_PATH}")
generator = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(generator)


class IconGeneratorTests(unittest.TestCase):
    def test_generated_source_is_deterministic(self) -> None:
        flat, mixed = generator.build_art_sets()
        self.assertEqual(
            generator.render_source(flat, mixed),
            generator.render_source(*generator.build_art_sets()),
        )

    def test_both_icon_sets_have_seven_valid_32_by_32_images(self) -> None:
        flat, mixed = generator.build_art_sets()
        self.assertEqual(len(flat), 7)
        self.assertEqual(len(mixed), 7)
        for mode_name, icons in (("flat", flat), ("mixed", mixed)):
            for icon_name, rows in icons:
                with self.subTest(mode=mode_name, icon=icon_name):
                    self.assertEqual(len(rows), generator.N)
                    for row in rows:
                        self.assertEqual(len(row), generator.N)
                        self.assertLessEqual(set(row), {"#", ".", " "})

    def test_preview_png_has_the_png_signature(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "icons.png"
            self.assertEqual(generator.main(["--check", "--png", str(output)]), 0)
            self.assertEqual(
                output.read_bytes()[:8],
                bytes([137, 80, 78, 71, 13, 10, 26, 10]),
            )

    def test_check_mode_passes_without_rewriting_a_current_file(self) -> None:
        flat, mixed = generator.build_art_sets()
        expected = generator.render_source(flat, mixed)
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "vy_icons_data.inc"
            with patch.object(generator, "OUTPUT_FILE", output):
                output.write_text(expected, encoding="utf-8")
                self.assertEqual(generator.main(["--check"]), 0)
                self.assertEqual(output.read_text(encoding="utf-8"), expected)

    def test_check_mode_fails_without_repairing_a_stale_file(self) -> None:
        flat, mixed = generator.build_art_sets()
        expected = generator.render_source(flat, mixed)
        stale = expected + "{ stale manual edit }\\n"
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "vy_icons_data.inc"
            with patch.object(generator, "OUTPUT_FILE", output):
                output.write_text(stale, encoding="utf-8")
                self.assertEqual(generator.main(["--check"]), 1)
                self.assertEqual(output.read_text(encoding="utf-8"), stale)

    def test_check_mode_fails_when_the_generated_file_is_missing(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "missing.inc"
            with patch.object(generator, "OUTPUT_FILE", output):
                self.assertEqual(generator.main(["--check"]), 1)
                self.assertFalse(output.exists())


if __name__ == "__main__":
    unittest.main()
