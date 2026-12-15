# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Regression tests for deterministic icon generation and read-only check mode."""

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
    def setUp(self) -> None:
        self.flat, self.mixed = generator.build_art_sets()
        self.expected = generator.render_source(self.flat, self.mixed)

    def test_both_sets_are_deterministic_and_32_by_32(self) -> None:
        self.assertEqual(self.expected, generator.render_source(*generator.build_art_sets()))
        self.assertEqual(len(self.flat), 7)
        self.assertEqual(len(self.mixed), 7)
        for style, icons in (("flat", self.flat), ("mixed", self.mixed)):
            for name, rows in icons:
                with self.subTest(style=style, icon=name):
                    self.assertEqual(len(rows), 32)
                    for row in rows:
                        self.assertEqual(len(row), 32)
                        self.assertLessEqual(set(row), {"#", ".", " "})

    def test_check_mode_passes_without_rewriting_current_file(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "vy_icons_data.inc"
            with patch.object(generator, "OUTPUT_FILE", output):
                output.write_text(self.expected, encoding="utf-8")
                before = output.stat().st_mtime_ns
                self.assertEqual(generator.main(["--check"]), 0)
                self.assertEqual(output.read_text(encoding="utf-8"), self.expected)
                self.assertEqual(output.stat().st_mtime_ns, before)

    def test_check_mode_rejects_stale_file_without_repairing_it(self) -> None:
        stale = self.expected + "{ stale manual edit }\\n"
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "vy_icons_data.inc"
            with patch.object(generator, "OUTPUT_FILE", output):
                output.write_text(stale, encoding="utf-8")
                self.assertEqual(generator.main(["--check"]), 1)
                self.assertEqual(output.read_text(encoding="utf-8"), stale)

    def test_check_mode_rejects_missing_file(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "missing.inc"
            with patch.object(generator, "OUTPUT_FILE", output):
                self.assertEqual(generator.main(["--check"]), 1)
                self.assertFalse(output.exists())

    def test_png_preview_has_a_valid_signature(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "icons.png"
            with patch.object(generator, "OUTPUT_FILE", Path(directory) / "current.inc"):
                Path(generator.OUTPUT_FILE).write_text(self.expected, encoding="utf-8")
                self.assertEqual(generator.main(["--check", "--png", str(output)]), 0)
            self.assertEqual(output.read_bytes()[:8], bytes([137, 80, 78, 71, 13, 10, 26, 10]))


if __name__ == "__main__":
    unittest.main()
