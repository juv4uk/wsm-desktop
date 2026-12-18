# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Contracts enforced by the native FPC hardware classifier."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_source_text(path: Path) -> str:
    """Текст джерела в KOI8-U або UTF-8.

    Код Вишні переведено на KOI8-U (#2506), тож перевірка читає обидва
    кодування явно: спершу UTF-8, далі KOI8-U, на всьому іншому — явна
    відмова. Це не послаблення: зіпсований файл, як і раніше, валить тест.
    """
    data = path.read_bytes()
    for encoding in ("utf-8", "koi8-u"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise ValueError(f"{path}: текст не є ні UTF-8, ні KOI8-U")
SRC = ROOT / "tools" / "pascal" / "wsm_classify.pas"


class FpcClassifierContractTests(unittest.TestCase):
    def setUp(self) -> None:
        self.pas = read_source_text(SRC)

    def test_native_subsystem_set_is_explicit(self) -> None:
        names = set(re.findall(r"\(Name: '([a-z]+)'", self.pas))
        self.assertEqual(
            names,
            {"cpu", "memory", "storage", "graphics", "network", "audio",
             "bluetooth", "input", "usb", "camera", "other"},
        )

    def test_native_category_lists_are_explicit(self) -> None:
        self.assertIn("'gpu|display'", self.pas)
        self.assertIn("'storage-controller|storage-device'", self.pas)

    def test_certified_stays_at_zero(self) -> None:
        """A summary that could say CERTIFIED would authorise a plan it cannot support."""
        self.assertIn('"CERTIFIED":0', self.pas)
        self.assertNotIn("LevelCertified", self.pas)

    def test_a_passed_test_never_promotes_a_subsystem(self) -> None:
        """Only driver-bound-not-tested and candidate-only count as known."""
        self.assertIn("'driver-bound-not-tested'", self.pas)
        self.assertIn("'candidate-only'", self.pas)
        self.assertNotIn("'supported-tested'", self.pas)

    def test_a_failed_function_blocks_known(self) -> None:
        self.assertIn("HasFailedFunction", self.pas)
        self.assertIn("AnyFailed", self.pas)

    def test_built_in_drivers_are_not_false_unknowns(self) -> None:
        self.assertIn("bound_driver", self.pas)

    def test_evidence_device_ids_are_json_escaped(self) -> None:
        self.assertIn("function JsonEscape", self.pas)
        self.assertIn("JsonEscape(Str(Device, 'device_id') + '=' + State)", self.pas)
        self.assertIn("Chr(92) + Chr(92)", self.pas)
        self.assertIn("IntToHex(Ord(C), 4)", self.pas)


class SafetyTests(unittest.TestCase):
    def setUp(self) -> None:
        self.pas = read_source_text(SRC)

    def test_no_write_path(self) -> None:
        for forbidden in ("Rewrite(", "Append(", "fpWrite"):
            self.assertNotIn(forbidden, self.pas, f"write path present: {forbidden}")

    def test_a_malformed_report_is_rejected(self) -> None:
        self.assertIn("not valid JSON", self.pas)
        self.assertIn("Halt(4)", self.pas)

    def test_no_external_json_library(self) -> None:
        """fpjson ships with FPC; anything else re-adds the dependency."""
        self.assertIn("fpjson", self.pas)
        for marker in ("synapse", "lazjson", "superobject"):
            self.assertNotIn(marker, self.pas)

    def test_no_dead_placeholders(self) -> None:
        self.assertNotIn("placeholder", self.pas.lower())


if __name__ == "__main__":
    unittest.main()
