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
    def test_uppercase_and_lowercase_candidates_pass_full_validation(self) -> None:
        glyph.check()
        self.assertEqual(len(glyph.UPPER_CANDIDATES), 3)
        self.assertEqual(len(glyph.CANDIDATES), 3)
        for candidate in glyph.UPPER_CANDIDATES + glyph.CANDIDATES:
            self.assertEqual(len(glyph.validate(candidate.rows)), 16)

    def test_candidates_are_distinct_and_share_three_design_families(self) -> None:
        upper_keys = [candidate.key for candidate in glyph.UPPER_CANDIDATES]
        lower_keys = [candidate.key for candidate in glyph.CANDIDATES]
        upper_shapes = [candidate.rows for candidate in glyph.UPPER_CANDIDATES]
        lower_shapes = [candidate.rows for candidate in glyph.CANDIDATES]
        self.assertTrue(all(key.startswith("u0417-") for key in upper_keys))
        self.assertTrue(all(key.startswith("u0437-") for key in lower_keys))
        self.assertEqual(len(set(upper_shapes)), len(upper_shapes))
        self.assertEqual(len(set(lower_shapes)), len(lower_shapes))
        family = lambda key: key.split("-", 2)[2]
        self.assertEqual({family(key) for key in upper_keys}, {family(key) for key in lower_keys})

    def test_validator_rejects_disconnected_ink(self) -> None:
        disconnected = ("#" + "." * 15,) + ("." * 16,) * 14 + ("." * 15 + "#",)
        with self.assertRaisesRegex(glyph.GlyphError, "розірваний"):
            glyph.validate(disconnected)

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
        self.assertEqual(height, 2 * 16 * 12 + 3 * 3)
        self.assertEqual((depth, color_type), (8, 0))
        self.assertEqual(len(zlib.decompress(chunks[b"IDAT"])), height * (width + 1))


if __name__ == "__main__":
    unittest.main()
