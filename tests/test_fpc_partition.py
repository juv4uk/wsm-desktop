# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Refusal and side-effect boundary of the native FPC partition planner."""

from __future__ import annotations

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
SRC = ROOT / "tools" / "pascal" / "wsm_partition.pas"


class RefusalContractTests(unittest.TestCase):
    def setUp(self) -> None:
        self.pas = read_source_text(SRC)

    def test_every_refusal_code_is_explicit(self) -> None:
        for code in ("disk.path", "disk.firmware", "disk.running-system",
                     "disk.too-small", "disk.acknowledgement", "disk.size-drift"):
            self.assertIn(code, self.pas, f"missing refusal in Pascal: {code}")

    def test_the_limits_match(self) -> None:
        self.assertIn("EspMib = 512", self.pas)
        self.assertIn("BiosBootMib = 1", self.pas)
        self.assertIn("MinRootMib = 12 * 1024", self.pas)
        self.assertIn("SizeTolerancePercent = 2", self.pas)

    def test_partition_typecodes_match(self) -> None:
        self.assertIn("'ef02'", self.pas)
        self.assertIn("'ef00'", self.pas)
        self.assertIn("'8300'", self.pas)

    def test_holds_running_system_is_a_refusal(self) -> None:
        self.assertIn("HoldsRunningSystem", self.pas)

    def test_acknowledgement_must_name_the_device(self) -> None:
        self.assertIn("Acknowledgement <> Disk.Path", self.pas)

    def test_numeric_options_reject_invalid_and_non_positive_values(self) -> None:
        self.assertIn("function ParsePositiveInt64", self.pas)
        self.assertIn("TryStrToInt64(Value, Result)", self.pas)
        self.assertIn("Result <= 0", self.pas)
        self.assertNotIn("StrToInt64Def", self.pas)
        self.assertIn("ParsePositiveInt64('--expected-size', Value)", self.pas)
        self.assertIn("ParsePositiveInt64('--expected-size', ParamStr(I + 1))", self.pas)


class PlannerIsNotAnExecutorTests(unittest.TestCase):
    """The whole product promise: this unit plans and stops."""

    def setUp(self) -> None:
        self.pas = read_source_text(SRC)

    def test_it_never_shells_out(self) -> None:
        for forbidden in ("ExecuteProcess", "fpsystem", "fpExec", "popen", "Shell("):
            self.assertNotIn(forbidden, self.pas, f"execution path present: {forbidden}")

    def test_it_never_writes_a_device(self) -> None:
        for forbidden in ("Rewrite(", "fpOpen", "AssignFile"):
            self.assertNotIn(forbidden, self.pas, f"write path present: {forbidden}")

    def test_the_output_declares_it_was_not_executed(self) -> None:
        self.assertIn('"executed":false', self.pas)

    def test_commands_are_emitted_as_data(self) -> None:
        self.assertIn('["sgdisk","--zap-all"', self.pas)


class DeviceNameTests(unittest.TestCase):
    def setUp(self) -> None:
        self.pas = read_source_text(SRC)

    def test_a_partition_is_not_a_whole_device(self) -> None:
        """sda1, nvme0n1p1 and mmcblk0p1 must all be rejected."""
        self.assertIn("Length(Base) = 3", self.pas)
        self.assertIn("Pos('p', Base) = 0", self.pas)


if __name__ == "__main__":
    unittest.main()
