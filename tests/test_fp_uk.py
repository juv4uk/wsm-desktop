# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Таблиця українських рядків fp: кожен рядок кодується, сценарій sed узгоджений з таблицею."""
import importlib.util
import re
import unittest
from pathlib import Path

FP = Path(__file__).resolve().parents[1] / "ui" / "fp"


def _load_gen():
    src = (FP / "gen_uk.py").read_text(encoding="utf8").replace("\nmain()\n", "\n")
    ns: dict = {}
    exec(compile(src, "gen_uk.py", "exec"), ns)  # noqa: S102 - наш власний файл
    return ns


class FpUkrainianTests(unittest.TestCase):
    def test_every_translation_encodes(self) -> None:
        gen = _load_gen()
        count = 0
        for line in (FP / "uk-ide.tsv").read_text(encoding="utf8").splitlines():
            if not line or line.startswith("#"):
                continue
            key, uk = line.split("\t", 1)
            gen["encode"](uk)
            count += 1
        self.assertGreater(count, 400)

    def test_sed_is_ascii_and_has_rules(self) -> None:
        text = (FP / "uk-ide.sed").read_bytes().decode("ascii")
        rules = [ln for ln in text.splitlines() if ln.startswith("s|")]
        self.assertGreater(len(rules), 400)
        for rule in rules:
            self.assertTrue(re.search(r"#\$[0-9A-F]{2}|'", rule))

    def test_slots_do_not_touch_box_drawing(self) -> None:
        gen = _load_gen()
        for code in gen["CODE"].values():
            self.assertFalse(0xB0 <= code <= 0xDF, hex(code))
        self.assertEqual(len(set(gen["CODE"].values())), 66)


if __name__ == "__main__":
    unittest.main()
