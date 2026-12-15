# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Offline unit tests for the headless QEMU icon-style acceptance harness."""

from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HARNESS_PATH = ROOT / "ui" / "tools" / "qemu_icons_acceptance.py"
SPEC = importlib.util.spec_from_file_location("wsm_qemu_icons_acceptance", HARNESS_PATH)
if SPEC is None or SPEC.loader is None:
    raise RuntimeError(f"cannot load QEMU icon acceptance harness: {HARNESS_PATH}")
HARNESS = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(HARNESS)


class PpmTests(unittest.TestCase):
    def test_parse_binary_ppm(self) -> None:
        pixels = bytes((0, 0, 0, 255, 255, 255))
        path = Path(tempfile.mkstemp(suffix=".ppm")[1])
        try:
            path.write_bytes(b"P6\n2 1\n255\n" + pixels)
            image = HARNESS.parse_ppm(path)
        finally:
            path.unlink(missing_ok=True)
        self.assertEqual((image.width, image.height, image.pixels), (2, 1, pixels))

    def test_parse_binary_ppm_with_comments_and_crlf(self) -> None:
        pixels = bytes((1, 2, 3, 4, 5, 6))
        path = Path(tempfile.mkstemp(suffix=".ppm")[1])
        try:
            path.write_bytes(b"P6\r\n# qemu screendump\r\n2 1\r\n255\r\n" + pixels)
            image = HARNESS.parse_ppm(path)
        finally:
            path.unlink(missing_ok=True)
        self.assertEqual(image.pixels, pixels)

    def test_reject_wrong_magic_and_truncated_pixels(self) -> None:
        path = Path(tempfile.mkstemp(suffix=".ppm")[1])
        try:
            path.write_bytes(b"P3\n1 1\n255\n0 0 0\n")
            with self.assertRaisesRegex(ValueError, "expected binary PPM"):
                HARNESS.parse_ppm(path)
            path.write_bytes(b"P6\n2 1\n255\n\x00\x00\x00")
            with self.assertRaisesRegex(ValueError, "expected 6 RGB bytes"):
                HARNESS.parse_ppm(path)
        finally:
            path.unlink(missing_ok=True)

    def test_ppm_to_png_writes_valid_signature_and_geometry(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            destination = Path(temporary) / "screen.png"
            image = HARNESS.PPM(2, 1, bytes((0, 0, 0, 255, 255, 255)))
            HARNESS.ppm_to_png(image, destination)
            data = destination.read_bytes()
        self.assertTrue(data.startswith(b"\x89PNG\r\n\x1a\n"))
        self.assertEqual(int.from_bytes(data[16:20], "big"), 2)
        self.assertEqual(int.from_bytes(data[20:24], "big"), 1)


class IconContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.flat, cls.mixed, cls.mask, cls.positions = HARNESS.load_icon_contract()

    def test_main_contains_seven_32_pixel_icons_and_the_expected_policy(self) -> None:
        self.assertEqual(len(self.flat), 7)
        self.assertEqual(len(self.mixed), 7)
        self.assertEqual(self.mask, [False, True, False, True, False, False, True])
        self.assertEqual(len(self.positions), 7)
        for name, rows in self.flat + self.mixed:
            with self.subTest(icon=name):
                self.assertEqual(len(rows), 32)
                self.assertTrue(all(len(row) == 32 for row in rows))
                self.assertTrue(all(set(row) <= {"#", ".", " "} for row in rows))

    def test_flat_and_mixed_sets_obey_the_per_icon_policy(self) -> None:
        flat = dict(self.flat)
        mixed = dict(self.mixed)
        self.assertEqual(list(flat), list(mixed))
        for index, name in enumerate(flat):
            with self.subTest(icon=name):
                self.assertEqual(mixed[name] != flat[name], self.mask[index])

    def test_pixel_match_checks_each_visible_icon_pixel(self) -> None:
        width, height = HARNESS.SCREEN_W, HARNESS.SCREEN_H
        pixels = bytearray(bytes((96, 96, 96)) * width * height)
        for rows, (x0, y0) in zip(self.flat, self.positions, strict=True):
            for y, row in enumerate(rows):
                for x, symbol in enumerate(row):
                    if symbol == " ":
                        continue
                    value = 0 if symbol == "#" else 255
                    offset = ((y0 + y) * width + x0 + x) * 3
                    pixels[offset:offset + 3] = bytes((value, value, value))
        image = HARNESS.PPM(width, height, bytes(pixels))
        valid, inverted, scores = HARNESS.validate_icon_set(image, self.flat, self.positions)
        self.assertTrue(valid)
        self.assertFalse(inverted)
        self.assertEqual(scores, [1.0] * 7)

    def test_pixel_match_detects_a_single_wrong_visible_pixel(self) -> None:
        width, height = HARNESS.SCREEN_W, HARNESS.SCREEN_H
        pixels = bytearray(bytes((96, 96, 96)) * width * height)
        for rows, (x0, y0) in zip(self.flat, self.positions, strict=True):
            for y, row in enumerate(rows):
                for x, symbol in enumerate(row):
                    if symbol == " ":
                        continue
                    value = 0 if symbol == "#" else 255
                    offset = ((y0 + y) * width + x0 + x) * 3
                    pixels[offset:offset + 3] = bytes((value, value, value))
        first_rows = self.flat[0][1]
        x0, y0 = self.positions[0]
        y = next(i for i, row in enumerate(first_rows) if "#" in row)
        x = first_rows[y].index("#")
        offset = ((y0 + y) * width + x0 + x) * 3
        pixels[offset:offset + 3] = bytes((255, 255, 255))
        image = HARNESS.PPM(width, height, bytes(pixels))
        valid, _, scores = HARNESS.validate_icon_set(image, self.flat, self.positions)
        self.assertFalse(valid)
        self.assertLess(scores[0], 1.0)

    def test_crop_icon_returns_only_the_32_by_32_rgb_patch(self) -> None:
        width, height = HARNESS.SCREEN_W, HARNESS.SCREEN_H
        image = HARNESS.PPM(width, height, bytes((7, 8, 9)) * width * height)
        crop = HARNESS.crop_icon(image, self.positions[0])
        self.assertEqual(len(crop), 32 * 32 * 3)
        self.assertEqual(crop[:3], bytes((7, 8, 9)))


if __name__ == "__main__":
    unittest.main()
