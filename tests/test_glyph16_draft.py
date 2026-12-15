#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""CI tests for the isolated 16×16 Ukrainian glyph sketch tool."""

from __future__ import annotations

import importlib.util
import struct
import sys
import tempfile
import unittest
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / "ui" / "tools" / "glyph16_draft.py"
SPEC = importlib.util.spec_from_file_location("glyph16_draft", TOOL)
assert SPEC is not None and SPEC.loader is not None
glyph = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = glyph
SPEC.loader.exec_module(glyph)


class Glyph16DraftTests(unittest.TestCase):
    def test_candidates_pass_full_validation(self) -> None:
        glyph.check()
        self.assertEqual(len(glyph.CANDIDATES), 3)
        for candidate in glyph.CANDIDATES:
            self.assertEqual(len(glyph.validate(candidate.rows)), 16)

    def test_candidates_are_distinct_lowercase_ukrainian_ze_shapes(self) -> None:
        keys = [candidate.key for candidate in glyph.CANDIDATES]
        shapes = [candidate.rows for candidate in glyph.CANDIDATES]
        self.assertTrue(all(key.startswith("u0437-") for key in keys))
        self.assertEqual(len(set(shapes)), len(shapes))

    def test_validator_rejects_wrong_dimensions_and_symbols(self) -> None:
        with self.assertRaises(glyph.GlyphError):
            glyph.validate(("." * 16,) * 15)
        with self.assertRaises(glyph.GlyphError):
            glyph.validate(("." * 15 + "x",) * 16)
        with self.assertRaises(glyph.GlyphError):
            glyph.validate(("." * 16,) * 16)

    def test_png_is_well_formed_and_has_expected_dimensions(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "contact-sheet.png"
            glyph.render_png(output)
            data = output.read_bytes()

        self.assertTrue(data.startswith(b"\x89PNG\r\n\x1a\n"))
        offset = 8
        chunks: dict[bytes, bytes] = {}
        while offset < len(data):
            length = struct.unpack(">I", data[offset : offset + 4])[0]
            kind = data[offset + 4 : offset + 8]
            payload = data[offset + 8 : offset + 8 + length]
            crc = struct.unpack(">I", data[offset + 8 + length : offset + 12 + length])[0]
            self.assertEqual(crc, zlib.crc32(kind + payload) & 0xFFFFFFFF)
            chunks[kind] = chunks.get(kind, b"") + payload
            offset += 12 + length
            if kind == b"IEND":
                break

        self.assertIn(b"IHDR", chunks)
        width, height, depth, color_type, *_ = struct.unpack(">IIBBBBB", chunks[b"IHDR"])
        self.assertEqual(width, 3 * 16 * 12 + 4 * 3)
        self.assertEqual(height, 16 * 12 + 2 * 3)
        self.assertEqual((depth, color_type), (8, 0))
        self.assertEqual(len(zlib.decompress(chunks[b"IDAT"])), height * (width + 1))


if __name__ == "__main__":
    unittest.main()
