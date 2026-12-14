# SPDX-License-Identifier: LicenseRef-Volnist
"""Піксельний шрифт «Вишнева» (#948): формат, повнота абетки, актуальність генерації.

Шрифт лежить у ui/fonts/vyshneva.txt, а ui/src/vy_fontdata.pas із нього
породжений. Тест відокремлено від test_ui_m0.py, бо не потребує компілятора FPC.
"""

from __future__ import annotations

import importlib.util
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GEN = ROOT / "ui" / "tools" / "gen_font.py"
SRC = ROOT / "ui" / "fonts" / "vyshneva.txt"

spec = importlib.util.spec_from_file_location("gen_font", GEN)
gen_font = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(gen_font)

UKRAINIAN_LOWER = "абвгґдеєжзиіїйклмнопрстуфхцчшщьюя"
UKRAINIAN_UPPER = UKRAINIAN_LOWER.upper()


def rows_of(glyphs: dict, code: int) -> list[str]:
    width, data = glyphs[code]
    return ["".join("#" if byte & (0x80 >> c) else "." for c in range(width)) for byte in data]


class FontTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.glyphs = gen_font.parse(SRC.read_text(encoding="utf-8"))

    def test_generated_pascal_is_up_to_date(self) -> None:
        result = subprocess.run([sys.executable, str(GEN), "--check"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_whole_ukrainian_alphabet_is_present(self) -> None:
        missing = [ch for ch in UKRAINIAN_LOWER + UKRAINIAN_UPPER if ord(ch) not in self.glyphs]
        self.assertEqual(missing, [])
        self.assertEqual(len(UKRAINIAN_LOWER), 33)

    def test_apostrophe_in_all_three_spellings(self) -> None:
        for code in (0x27, 0x2019, 0x2BC):
            with self.subTest(code=hex(code)):
                self.assertIn(code, self.glyphs)

    def test_latin_digits_and_replacement_glyph(self) -> None:
        for ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789":
            self.assertIn(ord(ch), self.glyphs, ch)
        self.assertIn(0xFFFD, self.glyphs)

    def test_all_printable_ascii_is_present(self) -> None:
        # програми з кодом (IDE fp) користуються усіма знаками ASCII
        missing = [chr(c) for c in range(0x20, 0x7F) if c not in self.glyphs]
        self.assertEqual(missing, [])

    def test_every_visible_glyph_has_pixels_and_fits_the_cell(self) -> None:
        for code, (width, data) in self.glyphs.items():
            if code == 0x20:
                continue
            with self.subTest(code=hex(code)):
                self.assertTrue(any(data), "порожня літера")
                self.assertLessEqual(width, 8)
                for byte in data:
                    self.assertEqual(byte & ((1 << (8 - width)) - 1), 0, "піксель за шириною літери")

    def test_ukrainian_letters_are_distinct_shapes(self) -> None:
        # Повторюваний малюнок означає помилку копіювання (псевдоніми лише для латиниці).
        seen: dict[tuple, str] = {}
        for ch in UKRAINIAN_LOWER + UKRAINIAN_UPPER:
            shape = self.glyphs[ord(ch)]
            shape_key = (shape[0], tuple(shape[1]))
            self.assertNotIn(shape_key, seen, f"{ch} має ту саму форму, що {seen.get(shape_key)}")
            seen[shape_key] = ch

    def test_ukrainian_i_and_yi_are_not_latin_lookalike_mistakes(self) -> None:
        self.assertEqual(rows_of(self.glyphs, ord("ї"))[0], "#.#")
        self.assertNotEqual(self.glyphs[ord("і")], self.glyphs[ord("ї")])
        self.assertNotEqual(self.glyphs[ord("г")], self.glyphs[ord("ґ")])
        self.assertNotEqual(self.glyphs[ord("е")], self.glyphs[ord("є")])

    def test_latin_lookalikes_share_the_cyrillic_shape(self) -> None:
        self.assertEqual(self.glyphs[ord("A")], self.glyphs[ord("А")])
        self.assertEqual(self.glyphs[ord("o")], self.glyphs[ord("о")])

    def test_ruler_rows_hold_caps_and_descenders(self) -> None:
        # великі літери не торкаються рядків виносних елементів, р і у їх мають
        self.assertEqual(self.glyphs[ord("П")][1][7:], [0, 0])
        self.assertTrue(any(self.glyphs[ord("р")][1][7:]))
        self.assertTrue(any(self.glyphs[ord("у")][1][7:]))
        self.assertEqual(self.glyphs[ord("а")][1][:2], [0, 0], "мала літера не вища за x-висоту")


class GeneratorRejectsBadFontsTest(unittest.TestCase):
    BASE = "U+FFFD � y=0\n#\n"

    def parse(self, body: str):
        return gen_font.parse(body + "\n" + self.BASE)

    def test_uneven_rows(self) -> None:
        with self.assertRaises(gen_font.FontError):
            self.parse("U+0041 A y=0\n##\n#\n")

    def test_stray_character(self) -> None:
        with self.assertRaises(gen_font.FontError):
            self.parse("U+0041 A y=0\n#x\n")

    def test_duplicate_code(self) -> None:
        with self.assertRaises(gen_font.FontError):
            self.parse("U+0041 A y=0\n#\n\nU+0041 A y=0\n#\n")

    def test_alias_to_missing_glyph(self) -> None:
        with self.assertRaises(gen_font.FontError):
            self.parse("U+0041 A = U+0999\n")

    def test_glyph_leaves_the_cell(self) -> None:
        with self.assertRaises(gen_font.FontError):
            self.parse("U+0041 A y=8\n#\n#\n")

    def test_too_wide(self) -> None:
        with self.assertRaises(gen_font.FontError):
            self.parse("U+0041 A y=0\n#########\n")

    def test_missing_replacement_glyph(self) -> None:
        with self.assertRaises(gen_font.FontError):
            gen_font.parse("U+0041 A y=0\n#\n")

    def test_not_a_header(self) -> None:
        with self.assertRaises(gen_font.FontError):
            self.parse("це не заголовок\n")

    def test_alias_may_be_defined_before_its_target(self) -> None:
        glyphs = self.parse("U+0042 B = U+0041\n\nU+0041 A y=0\n#\n")
        self.assertEqual(glyphs[0x42], glyphs[0x41])


if __name__ == "__main__":
    unittest.main()
