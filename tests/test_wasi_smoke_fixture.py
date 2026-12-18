# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The first WASI smoke must have a byte-exact expectation, not a description."""

from __future__ import annotations

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_source_text(path):
    """Текст джерела в KOI8-U або UTF-8 (вказівка власника: усе дерево KOI8-U)."""
    from pathlib import Path as _P
    data = _P(str(path)).read_bytes()
    for encoding in ("utf-8", "koi8-u"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise ValueError(f"{path}: текст не є ні UTF-8, ні KOI8-U")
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


class FixtureMatchesTheMakefileInputTests(unittest.TestCase):
    """The fixture must describe the SAME disk and size the Makefile passes.

    Without this, changing the input in the Makefile leaves a stale fixture that
    still passes every other test - the run would then fail for a reason that
    has nothing to do with the code.
    """

    def input_line(self, variable: str) -> dict[str, str]:
        text = read_source_text(MAKE)
        line = next(l for l in text.splitlines() if l.startswith(f"{variable} ="))
        words = line.split("=", 1)[1].split()
        return dict(zip(words[0::2], words[1::2]))

    def test_the_uefi_fixture_matches_the_uefi_input(self) -> None:
        spec = self.input_line("WASI_SMOKE_INPUT")
        data = json.loads((ROOT / "tools" / "pascal" / "expected"
                           / "wsm-partition-uefi.json").read_bytes())
        self.assertEqual(data["firmware"], spec["--firmware"])
        self.assertEqual(data["disk"], spec["--disk"])
        self.assertEqual(data["disk_size_bytes"], int(spec["--size"]))

    def test_the_bios_fixture_matches_the_bios_input(self) -> None:
        spec = self.input_line("WASI_SMOKE_BIOS_INPUT")
        data = json.loads((ROOT / "tools" / "pascal" / "expected"
                           / "wsm-partition-bios.json").read_bytes())
        self.assertEqual(data["firmware"], spec["--firmware"])
        self.assertEqual(data["disk"], spec["--disk"])
        self.assertEqual(data["disk_size_bytes"], int(spec["--size"]))

    def test_every_command_names_the_disk_from_the_input(self) -> None:
        """A command aimed at the wrong disk is the worst failure this can have."""
        for name, variable in (("wsm-partition-uefi.json", "WASI_SMOKE_INPUT"),
                               ("wsm-partition-bios.json", "WASI_SMOKE_BIOS_INPUT")):
            with self.subTest(fixture=name):
                disk = self.input_line(variable)["--disk"]
                data = json.loads((ROOT / "tools" / "pascal" / "expected"
                                   / name).read_bytes())
                for command in data["commands"]:
                    self.assertEqual(command[-1], disk)

    def test_the_partition_bounds_are_consistent_with_the_sizes(self) -> None:
        """The second partition must start where the first one ends."""
        for name in ("wsm-partition-uefi.json", "wsm-partition-bios.json"):
            with self.subTest(fixture=name):
                data = json.loads((ROOT / "tools" / "pascal" / "expected"
                                   / name).read_bytes())
                first, second = data["partitions"]
                self.assertEqual(first["end"], second["start"])


class MakeTargetTests(unittest.TestCase):
    def test_the_smoke_target_exists_and_names_the_runtime(self) -> None:
        text = read_source_text(MAKE)
        self.assertIn("wasi-smoke:", text)
        self.assertIn("wasmtime --runtime-version 51.0.0", text)

    def test_the_smoke_target_uses_the_native_shell_witness(self) -> None:
        text = read_source_text(MAKE)
        self.assertIn("bash ../../scripts/wasi-smoke.sh", text)
        self.assertIn("--runtime wasmtime --runtime-version 51.0.0", text)
        self.assertIn("--stdin-text", text)
        self.assertIn("--expect expected/wsm-partition-uefi.json", text)
        self.assertNotIn("wasi_smoke.py", text)

    def test_both_firmware_paths_are_covered(self) -> None:
        """A fixture for one branch would let the other rot unnoticed."""
        text = read_source_text(MAKE)
        self.assertIn("wasi-smoke-uefi", text)
        self.assertIn("wasi-smoke-bios", text)
        self.assertIn("--firmware bios", text)

    def test_the_smoke_is_not_part_of_the_default_build(self) -> None:
        """It needs a compiler that most hosts do not have."""
        line = [l for l in read_source_text(MAKE).splitlines() if l.startswith("all:")][0]
        self.assertNotIn("smoke", line)


if __name__ == "__main__":
    unittest.main()
