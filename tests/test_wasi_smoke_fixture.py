# SPDX-License-Identifier: LicenseRef-Volnist
"""The first WASI smoke must have a byte-exact expectation, not a description."""

from __future__ import annotations

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIXTURE = ROOT / "tools" / "pascal" / "expected" / "wsm-partition-uefi.json"
MAKE = ROOT / "tools" / "pascal" / "Makefile"


class FixtureTests(unittest.TestCase):
    def setUp(self) -> None:
        self.raw = FIXTURE.read_bytes()
        self.data = json.loads(self.raw)

    def test_the_fixture_is_a_single_line(self) -> None:
        """The program writes one WriteLn; a pretty-printed fixture would never match."""
        self.assertEqual(self.raw.count(b"\n"), 1)
        self.assertTrue(self.raw.endswith(b"\n"))

    def test_it_declares_the_layout_was_not_executed(self) -> None:
        self.assertFalse(self.data["executed"])

    def test_the_uefi_layout_has_an_esp_and_a_root(self) -> None:
        roles = [p["role"] for p in self.data["partitions"]]
        self.assertEqual(roles, ["esp", "root"])
        self.assertEqual(self.data["partitions"][0]["typecode"], "ef00")
        self.assertEqual(self.data["partitions"][1]["typecode"], "8300")

    def test_the_root_partition_runs_to_the_end(self) -> None:
        """End 0 means 'rest of the disk'; sgdisk reads it that way."""
        self.assertEqual(self.data["partitions"][1]["end"], "0")

    def test_the_commands_are_data_not_actions(self) -> None:
        self.assertEqual(self.data["commands"][0][:2], ["sgdisk", "--zap-all"])
        self.assertEqual(len(self.data["commands"]), 3)

    def test_the_first_partition_starts_at_one_mib(self) -> None:
        """A partition starting at 0 would overwrite the partition table itself."""
        self.assertEqual(self.data["partitions"][0]["start"], "1MiB")


class BiosFixtureTests(unittest.TestCase):
    """The other firmware branch: a BIOS boot partition instead of an ESP."""

    def setUp(self) -> None:
        self.path = ROOT / "tools" / "pascal" / "expected" / "wsm-partition-bios.json"
        self.raw = self.path.read_bytes()
        self.data = json.loads(self.raw)

    def test_it_exists_and_is_one_line(self) -> None:
        self.assertEqual(self.raw.count(b"\n"), 1)
        self.assertTrue(self.raw.endswith(b"\n"))

    def test_it_uses_a_bios_boot_partition_not_an_esp(self) -> None:
        roles = [p["role"] for p in self.data["partitions"]]
        self.assertEqual(roles, ["bios-grub", "root"])
        self.assertEqual(self.data["partitions"][0]["typecode"], "ef02")

    def test_the_bios_boot_partition_is_one_mib(self) -> None:
        """ef02 holds GRUB core.img; 1 MiB is the documented minimum, not a guess."""
        first = self.data["partitions"][0]
        self.assertEqual(first["start"], "1MiB")
        self.assertEqual(first["end"], "2MiB")

    def test_the_root_starts_after_the_bios_partition(self) -> None:
        self.assertEqual(self.data["partitions"][1]["start"], "2MiB")

    def test_it_is_not_executed(self) -> None:
        self.assertFalse(self.data["executed"])


class MakeTargetTests(unittest.TestCase):
    def test_the_smoke_target_exists_and_names_the_runtime(self) -> None:
        text = MAKE.read_text(encoding="utf-8")
        self.assertIn("wasi-smoke:", text)
        self.assertIn("wasmtime --runtime-version 51.0.0", text)

    def test_the_smoke_target_uses_the_witness_tool(self) -> None:
        text = MAKE.read_text(encoding="utf-8")
        self.assertIn("scripts/wasi_smoke.py", text)

    def test_both_firmware_paths_are_covered(self) -> None:
        """A fixture for one branch would let the other rot unnoticed."""
        text = MAKE.read_text(encoding="utf-8")
        self.assertIn("wasi-smoke-uefi", text)
        self.assertIn("wasi-smoke-bios", text)
        self.assertIn("--firmware bios", text)

    def test_the_smoke_is_not_part_of_the_default_build(self) -> None:
        """It needs a compiler that most hosts do not have."""
        line = [l for l in MAKE.read_text(encoding="utf-8").splitlines() if l.startswith("all:")][0]
        self.assertNotIn("smoke", line)


if __name__ == "__main__":
    unittest.main()
