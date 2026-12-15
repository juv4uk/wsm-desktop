# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Перевірки ізольованих ескізів великої української «З» 32×32."""

from __future__ import annotations

import importlib.util
import struct
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / "ui" / "tools" / "glyph32_draft.py"
SPEC = importlib.util.spec_from_file_location("glyph32_draft", TOOL)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError(f"не вдалося завантажити {TOOL}")
glyph = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = glyph
SPEC.loader.exec_module(glyph)


class Glyph32DraftTests(unittest.TestCase):
    def test_three_candidates_are_valid_32_by_32_glyphs(self) -> None:
        glyph.check()
        candidates = glyph.build_candidates()
        self.assertEqual(len(candidates), 3)
        for candidate in candidates:
            with self.subTest(candidate=candidate.key):
                self.assertEqual(len(glyph.validate(candidate.rows)), 32)
                self.assertEqual(glyph.component_count(candidate.rows), 1)
                self.assertGreater(glyph.ink_count(candidate.rows), 100)

    def test_candidates_are_distinct_and_use_cyrillic_capital_ze(self) -> None:
        candidates = glyph.build_candidates()
        self.assertTrue(all(c.key.startswith("u0417-") for c in candidates))
        self.assertEqual(len({c.key for c in candidates}), 3)
        self.assertEqual(len({c.rows for c in candidates}), 3)

    def test_generation_is_deterministic(self) -> None:
        first = glyph.build_candidates()
        second = glyph.build_candidates()
        self.assertEqual(first, second)

    def test_validator_rejects_wrong_dimensions_symbols_empty_and_disconnected(self) -> None:
        with self.assertRaises(glyph.GlyphError):
            glyph.validate(("." * 32,) * 31)
        with self.assertRaises(glyph.GlyphError):
            glyph.validate(("." * 31 + "x",) * 32)
        with self.assertRaises(glyph.GlyphError):
            glyph.validate(("." * 32,) * 32)
        disconnected = tuple(
            "#" + "." * 31 if y == 1 else "." * 31 + "#" if y == 20 else "." * 32
            for y in range(32)
        )
        with self.assertRaises(glyph.GlyphError):
            glyph.validate(disconnected)

    def test_validator_rejects_art_touching_outer_margin(self) -> None:
        clipped = tuple(
            "#" + "." * 31 if y == 0 else "." * 32
            for y in range(32)
        )
        with self.assertRaises(glyph.GlyphError):
            glyph.validate(clipped)

    def test_png_has_expected_dimensions_and_signature(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "glyphs.png"
            glyph.render_png(output)
            data = output.read_bytes()

        self.assertTrue(data.startswith(b"\x89PNG\r\n\x1a\n"))
        width, height = struct.unpack(">II", data[16:24])
        self.assertEqual(width, 3 * 32 * glyph.PANEL_SCALE + 4 * glyph.PANEL_GAP)
        self.assertEqual(
            height,
            glyph.LABEL_HEIGHT + 32 * glyph.PANEL_SCALE + 2 * glyph.PANEL_GAP,
        )


if __name__ == "__main__":
    unittest.main()
