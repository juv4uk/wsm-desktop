# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Regression tests for the generated desktop icon source."""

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


class IconGeneratorTests(unittest.TestCase):
    def test_checked_in_pascal_tables_match_the_generator(self) -> None:
        expected, _, _ = generator.render_source()
        actual = GENERATED_PATH.read_text(encoding="utf-8")
        self.assertEqual(actual, expected, "run python -X utf8 ui/tools/gen_icons.py")

    def test_generated_tables_are_deterministic(self) -> None:
        first, _, _ = generator.render_source()
        second, _, _ = generator.render_source()
        self.assertEqual(first, second)

    def test_both_icon_sets_have_seven_valid_32_by_32_images(self) -> None:
        _, flat, dithered = generator.render_source()
        self.assertEqual(len(generator.ICONS), 7)
        self.assertEqual(len(generator.DITHER), len(generator.ICONS))
        for style, icons in (("flat", flat), ("dithered", dithered)):
            with self.subTest(style=style):
                self.assertEqual(len(icons), 7)
                for name, rows in icons:
                    with self.subTest(icon=name):
                        self.assertEqual(len(rows), generator.N)
                        for row in rows:
                            self.assertEqual(len(row), generator.N)
                            self.assertLessEqual(set(row), {"#", ".", " "})

    def test_check_mode_never_repairs_or_overwrites_a_stale_file(self) -> None:
        generated, _, _ = generator.render_source()
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "vy_icons_data.inc"
            with patch.object(generator, "OUTPUT_FILE", output):
                output.write_text(generated, encoding="utf-8")
                self.assertEqual(generator.main(["--check"]), 0)
                self.assertEqual(output.read_text(encoding="utf-8"), generated)

                stale = generated + "{ manual edit }\n"
                output.write_text(stale, encoding="utf-8")
                self.assertEqual(generator.main(["--check"]), 1)
                self.assertEqual(output.read_text(encoding="utf-8"), stale)

    def test_check_mode_fails_when_the_generated_file_is_missing(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "missing.inc"
            with patch.object(generator, "OUTPUT_FILE", output):
                self.assertEqual(generator.main(["--check"]), 1)
                self.assertFalse(output.exists())

    def test_preview_is_a_valid_png_for_both_icon_sets(self) -> None:
        _, flat, dithered = generator.render_source()
        with tempfile.TemporaryDirectory() as directory:
            preview = Path(directory) / "icons.png"
            generator.write_preview(preview, flat, dithered)
            payload = preview.read_bytes()
        self.assertTrue(payload.startswith(b"\x89PNG\r\n\x1a\n"))
        width, height = struct.unpack(">II", payload[16:24])
        self.assertEqual(width, (generator.N + 2) * len(flat) * 4)
        self.assertEqual(height, (generator.N + 2) * 4 * 2)


if __name__ == "__main__":
    unittest.main()
